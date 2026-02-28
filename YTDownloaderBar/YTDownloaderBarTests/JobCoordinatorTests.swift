import XCTest
@testable import YT_Downloader

@MainActor
final class JobCoordinatorTests: XCTestCase {
    private typealias ToolScanOverride = () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)

    private struct Harness {
        let queueScheduler: QueueScheduler
        let coordinator: JobCoordinator
    }

    private func makeHarness(
        processArgs: [String] = [],
        scanOverride: ToolScanOverride? = nil,
        preconfigureStore: ((DownloadJobStore, QueueScheduler) throws -> Void)? = nil
    ) throws -> Harness {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("job-coordinator-tests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite")
        try? FileManager.default.removeItem(at: dbURL)

        let jobStore = try DownloadJobStore(databaseURL: dbURL)
        let queueScheduler = QueueScheduler(store: jobStore)
        try preconfigureStore?(jobStore, queueScheduler)

        let runner = Runner(processArgumentsProvider: { processArgs })
        let toolLocator = ToolLocator(
            scanOverride: scanOverride,
            argumentsProvider: { processArgs }
        )
        let engineInstallCoordinator = EngineInstallCoordinator()
        let logURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("job-coordinator-tests", isDirectory: true)
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("log")
        let logWriter = try LogWriter(logURL: logURL)

        let coordinator = JobCoordinator(
            jobStore: jobStore,
            queueScheduler: queueScheduler,
            runner: runner,
            toolLocator: toolLocator,
            engineInstallCoordinator: engineInstallCoordinator,
            logWriter: logWriter
        )
        return Harness(queueScheduler: queueScheduler, coordinator: coordinator)
    }

    private func waitUntil(
        timeout: TimeInterval = 5,
        pollNanoseconds: UInt64 = 50_000_000,
        condition: @escaping () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return true
            }
            try? await Task.sleep(nanoseconds: pollNanoseconds)
        }
        return condition()
    }

    func testEnqueueAddsJob() async throws {
        let harness = try makeHarness()
        let urls = ["https://example.com/video"]
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .manual

        try await harness.coordinator.enqueue(urls: urls, settings: settings)

        XCTAssertEqual(harness.coordinator.queuedJobs.count, 1)
        XCTAssertEqual(harness.coordinator.queuedJobs.first?.urls.first, urls.first)
    }

    func testCancelRemovesQueuedJobAndMarksItCanceled() async throws {
        let harness = try makeHarness()
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .manual
        try await harness.coordinator.enqueue(urls: ["https://example.com/video"], settings: settings)

        guard let jobID = harness.coordinator.queuedJobs.first?.id else {
            return XCTFail("No job queued")
        }

        await harness.coordinator.cancel(jobID: jobID)

        XCTAssertTrue(harness.coordinator.queuedJobs.isEmpty)
        XCTAssertEqual(harness.coordinator.failedJobs.first?.id, jobID)
        XCTAssertEqual(harness.coordinator.failedJobs.first?.lifecycleState, .canceled)
    }

    func testInitializerLoadsQueuedAndActiveBucketsFromStore() async throws {
        let queuedID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let activeID = UUID(uuidString: "44444444-4444-4444-4444-444444444444")!
        let harness = try makeHarness(
            processArgs: ["--uitest"],
            preconfigureStore: { _, queueScheduler in
                let queued = DownloadJob(
                    id: queuedID,
                    createdAt: Date(timeIntervalSince1970: 1),
                    urls: ["https://example.com/queued"]
                )
                let active = DownloadJob(
                    id: activeID,
                    createdAt: Date(timeIntervalSince1970: 2),
                    urls: ["https://example.com/active"]
                )
                try queueScheduler.enqueue(queued)
                try queueScheduler.enqueue(active)
                try queueScheduler.markPreparing(jobID: active.id)
            }
        )

        let restored = await waitUntil(timeout: 2) {
            harness.coordinator.queuedJobs.count == 1 && harness.coordinator.activeJobs.count == 1
        }
        XCTAssertTrue(restored)
        XCTAssertEqual(harness.coordinator.queuedJobs.first?.id, queuedID)
        XCTAssertEqual(harness.coordinator.activeJobs.first?.id, activeID)
    }

    func testAutoRunCompletesWhenUITestSimulationIsEnabled() async throws {
        let harness = try makeHarness(processArgs: ["--uitest"])
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .autoAfterValidation

        try await harness.coordinator.enqueue(urls: ["https://example.com/auto-success"], settings: settings)

        let finished = await waitUntil {
            harness.coordinator.completedJobs.count == 1 || harness.coordinator.failedJobs.count == 1
        }
        XCTAssertTrue(finished)
        XCTAssertEqual(harness.coordinator.completedJobs.count, 1)
        XCTAssertTrue(harness.coordinator.failedJobs.isEmpty)
        XCTAssertTrue(harness.coordinator.queuedJobs.isEmpty)
        XCTAssertTrue(harness.coordinator.activeJobs.isEmpty)
        XCTAssertTrue(try harness.queueScheduler.fetchPendingJobs().isEmpty)
    }

    func testAutoRunFailsClosedWhenToolsAreMissing() async throws {
        let harness = try makeHarness(
            scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) }
        )
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .autoAfterValidation

        try await harness.coordinator.enqueue(urls: ["https://example.com/auto-failure"], settings: settings)

        let failed = await waitUntil {
            harness.coordinator.failedJobs.count == 1 && harness.coordinator.activeJobs.isEmpty
        }
        XCTAssertTrue(failed)
        XCTAssertEqual(harness.coordinator.failedJobs.first?.lifecycleState, .failed)
        XCTAssertTrue(harness.coordinator.completedJobs.isEmpty)
        XCTAssertTrue(try harness.queueScheduler.fetchPendingJobs().isEmpty)
    }

    func testCancelActiveRunTransitionsToCanceledState() async throws {
        let harness = try makeHarness(processArgs: ["--uitest", "--uitest-slow-run"])
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .autoAfterValidation
        try await harness.coordinator.enqueue(urls: ["https://example.com/active-cancel"], settings: settings)

        let started = await waitUntil { harness.coordinator.activeJobs.count == 1 }
        XCTAssertTrue(started)
        guard let activeID = harness.coordinator.activeJobs.first?.id else {
            return XCTFail("Expected an active job before cancellation")
        }

        await harness.coordinator.cancel(jobID: activeID)

        let canceled = await waitUntil {
            harness.coordinator.activeJobs.isEmpty &&
            harness.coordinator.failedJobs.contains(where: { $0.id == activeID && $0.lifecycleState == .canceled })
        }
        XCTAssertTrue(canceled)
        XCTAssertTrue(try harness.queueScheduler.fetchPendingJobs().isEmpty)
    }
}
