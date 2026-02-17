import Foundation

final class QueueScheduler {
    private let store: DownloadJobStore

    init(store: DownloadJobStore) {
        self.store = store
    }

    func restorePendingQueueItems() throws -> [QueueItem] {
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

    func enqueue(_ job: DownloadJob) throws {
        try store.enqueue(job)
    }

    func nextRunnableJob() throws -> PersistedDownloadJob? {
        try store.fetchPendingJobs().first
    }

    func markPreparing(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .preparing, lastError: nil)
    }

    func markFetchingInfo(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .fetchingInfo, lastError: nil)
    }

    func markDownloading(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .downloading, lastError: nil)
    }

    func markQueuedIfAvailable(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .queued, lastError: nil)
    }

    func markPostProcessing(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .postprocessing, lastError: nil)
    }

    func markCompleted(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .completed, lastError: nil)
    }

    func markFailed(jobID: UUID, message: String) throws {
        try store.updateState(jobID: jobID, state: .failed, lastError: message)
    }

    func markCanceled(jobID: UUID) throws {
        try store.updateState(jobID: jobID, state: .canceled, lastError: nil)
    }

    func markBlocked(jobID: UUID, message: String) throws {
        try store.updateState(jobID: jobID, state: .blocked, lastError: message)
    }

    func incrementAttempt(jobID: UUID) throws {
        try store.incrementAttempt(jobID: jobID)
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
