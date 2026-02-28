import Foundation
import Combine

protocol DownloadQueueManaging {
    func fetchPendingJobs() throws -> [PersistedDownloadJob]
    func restorePendingQueueItems() throws -> [QueueItem]
    func enqueue(_ job: DownloadJob) throws
    func remove(jobID: UUID) throws
    func clearAll() throws
    func nextRunnableJob() throws -> PersistedDownloadJob?
    func beginRunAttempt(jobID: UUID) throws
    func markQueuedIfAvailable(jobID: UUID) throws
    func markPostProcessing(jobID: UUID) throws
    func markCompleted(jobID: UUID) throws
    func markFailed(jobID: UUID, message: String) throws
    func markCanceled(jobID: UUID) throws
    func markBlocked(jobID: UUID, message: String) throws
}

final class DownloadQueueManager: DownloadQueueManaging {
    private let scheduler: QueueScheduler

    init(scheduler: QueueScheduler) {
        self.scheduler = scheduler
    }

    func fetchPendingJobs() throws -> [PersistedDownloadJob] {
        try scheduler.fetchPendingJobs()
    }

    func restorePendingQueueItems() throws -> [QueueItem] {
        try scheduler.restorePendingQueueItems()
    }

    func enqueue(_ job: DownloadJob) throws {
        try scheduler.enqueue(job)
    }

    func remove(jobID: UUID) throws {
        try scheduler.remove(jobID: jobID)
    }

    func clearAll() throws {
        try scheduler.clearAll()
    }

    func nextRunnableJob() throws -> PersistedDownloadJob? {
        try scheduler.nextRunnableJob()
    }

    func beginRunAttempt(jobID: UUID) throws {
        try scheduler.beginRunAttempt(jobID: jobID)
    }

    func markQueuedIfAvailable(jobID: UUID) throws {
        try scheduler.markQueuedIfAvailable(jobID: jobID)
    }

    func markPostProcessing(jobID: UUID) throws {
        try scheduler.markPostProcessing(jobID: jobID)
    }

    func markCompleted(jobID: UUID) throws {
        try scheduler.markCompleted(jobID: jobID)
    }

    func markFailed(jobID: UUID, message: String) throws {
        try scheduler.markFailed(jobID: jobID, message: message)
    }

    func markCanceled(jobID: UUID) throws {
        try scheduler.markCanceled(jobID: jobID)
    }

    func markBlocked(jobID: UUID, message: String) throws {
        try scheduler.markBlocked(jobID: jobID, message: message)
    }
}

@MainActor
final class JobCoordinator: ObservableObject {
    @Published private(set) var activeJobs: [DownloadJob] = []
    @Published private(set) var queuedJobs: [DownloadJob] = []
    @Published private(set) var completedJobs: [DownloadJob] = []
    @Published private(set) var failedJobs: [DownloadJob] = []

    private let jobStore: DownloadJobStore
    private let queueScheduler: QueueScheduler
    private let runner: Runner
    private let toolLocator: ToolLocator
    private let engineInstallCoordinator: EngineInstallCoordinator
    private let logWriter: LogWriter

    init(
        jobStore: DownloadJobStore,
        queueScheduler: QueueScheduler,
        runner: Runner,
        toolLocator: ToolLocator,
        engineInstallCoordinator: EngineInstallCoordinator,
        logWriter: LogWriter
    ) {
        self.jobStore = jobStore
        self.queueScheduler = queueScheduler
        self.runner = runner
        self.toolLocator = toolLocator
        self.engineInstallCoordinator = engineInstallCoordinator
        self.logWriter = logWriter

        Task { await loadJobs() }
    }

    func enqueue(urls: [String], settings: SettingsModel) async throws {
        let job = JobFactory.makeJob(urls: urls, settings: settings)
        try jobStore.enqueue(job)
        try queueScheduler.enqueue(job)
        queuedJobs.append(job)
        if settings.jobStartPolicy == .autoAfterValidation {
            await scheduleNextJob()
        }
    }

    func cancel(jobID: UUID) async {
        if let index = activeJobs.firstIndex(where: { $0.id == jobID }) {
            let job = activeJobs[index]
            runner.cancel()
            await handleCompletion(jobID: job.id, status: .canceled)
            return
        }

        if let index = queuedJobs.firstIndex(where: { $0.id == jobID }) {
            var job = queuedJobs.remove(at: index)
            job.lifecycleState = .canceled
            failedJobs.append(job)
            try? queueScheduler.markCanceled(jobID: jobID)
        }
    }

    private func loadJobs() async {
        do {
            let jobs = try jobStore.fetchPendingJobs().map(\.job)
            activeJobs = jobs.filter { $0.lifecycleState == .downloading || $0.lifecycleState == .preparing || $0.lifecycleState == .fetchingInfo || $0.lifecycleState == .postprocessing }
            queuedJobs = jobs.filter { $0.lifecycleState == .queued }
        } catch {
            // Keep defaults; tests and runtime can still proceed with empty state.
        }
    }

    private func scheduleNextJob() async {
        guard activeJobs.isEmpty, let nextJob = queuedJobs.first else { return }
        queuedJobs.removeFirst()
        var job = nextJob
        job.lifecycleState = .preparing
        activeJobs.append(job)

        do {
            let tools = try resolveToolPaths()
            try queueScheduler.markPreparing(jobID: job.id)
            let logURL = logFileURL(for: job)
            runner.run(job: job, tools: tools, logURL: logURL) { [weak self] result in
                Task { [weak self] in
                    switch result {
                    case .success:
                        await self?.handleCompletion(jobID: job.id, status: .completed)
                    case .failure(let error):
                        await self?.handleCompletion(jobID: job.id, status: .failed, error: error)
                    }
                }
            }
        } catch {
            await handleCompletion(jobID: job.id, status: .failed, error: error)
        }
    }

    private func handleCompletion(jobID: UUID, status: DownloadJobLifecycleState, error: Error? = nil) async {
        guard let index = activeJobs.firstIndex(where: { $0.id == jobID }) else { return }
        var job = activeJobs.remove(at: index)
        job.lifecycleState = status

        switch status {
        case .completed:
            completedJobs.append(job)
            try? queueScheduler.markCompleted(jobID: jobID)
        case .failed, .blocked:
            failedJobs.append(job)
            try? queueScheduler.markFailed(jobID: jobID, message: error?.localizedDescription ?? "Unknown error")
        case .canceled:
            failedJobs.append(job)
            try? queueScheduler.markCanceled(jobID: jobID)
        default:
            break
        }

        await scheduleNextJob()
    }

    private func resolveToolPaths() throws -> ToolPaths {
        try toolLocator.locate()
    }

    private func logFileURL(for job: DownloadJob) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
            .appendingPathComponent(job.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }
}

final class QueueScheduler {
    private let store: DownloadJobStore
    private let coordinationQueue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.queue-scheduler")

    init(store: DownloadJobStore) {
        self.store = store
    }

    func restorePendingQueueItems() throws -> [QueueItem] {
        try perform {
            try store.fetchPendingJobs().map { persisted in
                QueueItem(
                    id: persisted.job.id,
                    url: persisted.job.urls.first ?? "",
                    outputFolder: persisted.job.outputFolder,
                    createdAt: persisted.job.createdAt,
                    attemptCount: persisted.attemptCount,
                    state: mapLifecycleToQueueState(persisted.state),
                    lastErrorMessage: persisted.lastError
                )
            }
        }
    }

    func fetchPendingJobs() throws -> [PersistedDownloadJob] {
        try perform {
            try store.fetchPendingJobs()
        }
    }

    func enqueue(_ job: DownloadJob) throws {
        try perform {
            try store.enqueue(job)
        }
    }

    func remove(jobID: UUID) throws {
        try perform {
            try store.delete(jobID: jobID)
        }
    }

    func clearAll() throws {
        try perform {
            try store.deleteAll()
        }
    }

    func nextRunnableJob() throws -> PersistedDownloadJob? {
        try perform {
            try store.fetchPendingJobs().first
        }
    }

    func markPreparing(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .preparing, lastError: nil)
        }
    }

    func markFetchingInfo(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .fetchingInfo, lastError: nil)
        }
    }

    /// Atomically transitions a queued/canceled/failed item through running phases.
    func markRunning(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .queued, lastError: nil)
            try store.updateState(jobID: jobID, state: .fetchingInfo, lastError: nil)
            try store.updateState(jobID: jobID, state: .preparing, lastError: nil)
            try store.updateState(jobID: jobID, state: .downloading, lastError: nil)
        }
    }

    /// Atomically increments attempt counter and transitions to running.
    func beginRunAttempt(jobID: UUID) throws {
        try perform {
            try store.incrementAttempt(jobID: jobID)
            try store.updateState(jobID: jobID, state: .queued, lastError: nil)
            try store.updateState(jobID: jobID, state: .fetchingInfo, lastError: nil)
            try store.updateState(jobID: jobID, state: .preparing, lastError: nil)
            try store.updateState(jobID: jobID, state: .downloading, lastError: nil)
        }
    }

    func markDownloading(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .downloading, lastError: nil)
        }
    }

    func markQueuedIfAvailable(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .queued, lastError: nil)
        }
    }

    func markPostProcessing(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .postprocessing, lastError: nil)
        }
    }

    func markCompleted(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .completed, lastError: nil)
        }
    }

    func markFailed(jobID: UUID, message: String) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .failed, lastError: message)
        }
    }

    func markCanceled(jobID: UUID) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .canceled, lastError: nil)
        }
    }

    func markBlocked(jobID: UUID, message: String) throws {
        try perform {
            try store.updateState(jobID: jobID, state: .blocked, lastError: message)
        }
    }

    func incrementAttempt(jobID: UUID) throws {
        try perform {
            try store.incrementAttempt(jobID: jobID)
        }
    }

    private func perform<T>(_ work: () throws -> T) throws -> T {
        try coordinationQueue.sync {
            try work()
        }
    }

    private func mapLifecycleToQueueState(_ state: DownloadJobLifecycleState) -> QueueItemState {
        switch state {
        case .queued:
            return .queued
        case .fetchingInfo, .preparing, .downloading, .postprocessing:
            // In-progress persisted states are resumed as queued on next launch.
            return .queued
        case .completed:
            return .success
        case .failed:
            return .failed
        case .canceled:
            return .canceled
        case .blocked:
            return .failed
        }
    }
}
