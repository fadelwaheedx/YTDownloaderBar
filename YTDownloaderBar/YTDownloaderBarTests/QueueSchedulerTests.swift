import XCTest
@testable import YT_Downloader

final class QueueSchedulerTests: XCTestCase {
    private func makeStore() throws -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-scheduler-store-")
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite")
        return try DownloadJobStore(databaseURL: dbURL)
    }

    func testRestorePendingQueueItemsMapsInFlightStatesToQueued() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)

        let first = DownloadJob(
            id: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!,
            createdAt: Date(timeIntervalSince1970: 1),
            urls: ["https://example.com/one"]
        )
        try scheduler.enqueue(first)
        try scheduler.markFetchingInfo(jobID: first.id)

        let second = DownloadJob(
            id: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!,
            createdAt: Date(timeIntervalSince1970: 2),
            urls: ["https://example.com/two"]
        )
        try scheduler.enqueue(second)
        try scheduler.markFetchingInfo(jobID: second.id)
        try scheduler.markPreparing(jobID: second.id)
        try scheduler.markDownloading(jobID: second.id)
        try scheduler.markPostProcessing(jobID: second.id)

        let restored = try scheduler.restorePendingQueueItems()
        XCTAssertEqual(restored.count, 2)
        XCTAssertEqual(restored[0].id, first.id)
        XCTAssertEqual(restored[1].id, second.id)
        XCTAssertEqual(restored[0].state, .queued)
        XCTAssertEqual(restored[1].state, .queued)
    }

    func testNextRunnableJobReturnsFirstPendingByCreationOrder() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)

        let first = DownloadJob(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            createdAt: Date(timeIntervalSince1970: 10),
            urls: ["https://example.com/first"]
        )
        let second = DownloadJob(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            createdAt: Date(timeIntervalSince1970: 20),
            urls: ["https://example.com/second"]
        )

        try scheduler.enqueue(second)
        try scheduler.enqueue(first)

        let next = try scheduler.nextRunnableJob()
        XCTAssertEqual(next?.job.id, first.id)
    }

    func testMarkingLifecycleToCompletedRemovesJobFromPendingQueue() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let job = DownloadJob(urls: ["https://example.com/video"])
        try scheduler.enqueue(job)

        try scheduler.markFetchingInfo(jobID: job.id)
        try scheduler.markPreparing(jobID: job.id)
        try scheduler.markDownloading(jobID: job.id)
        try scheduler.markPostProcessing(jobID: job.id)
        try scheduler.markCompleted(jobID: job.id)

        let pending = try scheduler.restorePendingQueueItems()
        XCTAssertTrue(pending.isEmpty)
    }

    func testRetryFlowIncrementsAttemptAndClearsLastErrorWhenRequeued() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let job = DownloadJob(urls: ["https://example.com/retry"])
        try scheduler.enqueue(job)

        try scheduler.incrementAttempt(jobID: job.id)
        try scheduler.markFailed(jobID: job.id, message: "network error")
        try scheduler.markQueuedIfAvailable(jobID: job.id)

        guard let pending = try scheduler.nextRunnableJob() else {
            return XCTFail("Expected pending job after requeue")
        }
        XCTAssertEqual(pending.job.id, job.id)
        XCTAssertEqual(pending.attemptCount, 1)
        XCTAssertNil(pending.lastError)
    }

    func testBlockedAndCanceledTransitionsDoNotLeavePendingJobs() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let job = DownloadJob(urls: ["https://example.com/blocked"])
        try scheduler.enqueue(job)

        try scheduler.markBlocked(jobID: job.id, message: "policy blocked")
        XCTAssertTrue(try scheduler.restorePendingQueueItems().isEmpty)

        try scheduler.markQueuedIfAvailable(jobID: job.id)
        try scheduler.markCanceled(jobID: job.id)
        XCTAssertTrue(try scheduler.restorePendingQueueItems().isEmpty)
    }

    func testRapidConcurrentStartCancelCyclesRemainConsistent() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let job = DownloadJob(urls: ["https://example.com/stress"])
        try scheduler.enqueue(job)

        let queue = DispatchQueue(label: "QueueSchedulerTests.stress", attributes: .concurrent)
        let group = DispatchGroup()
        let lock = NSLock()
        var errors: [Error] = []

        for index in 0..<120 {
            group.enter()
            queue.async {
                defer { group.leave() }
                do {
                    try scheduler.markRunning(jobID: job.id)
                    if index.isMultiple(of: 3) {
                        try scheduler.markCanceled(jobID: job.id)
                    }
                    try scheduler.markQueuedIfAvailable(jobID: job.id)
                } catch {
                    lock.lock()
                    errors.append(error)
                    lock.unlock()
                }
            }
        }

        XCTAssertEqual(group.wait(timeout: .now() + 5), .success)
        XCTAssertTrue(errors.isEmpty, "Expected no transition errors, got \(errors)")

        let pending = try scheduler.nextRunnableJob()
        XCTAssertEqual(pending?.job.id, job.id)
        XCTAssertEqual(pending?.state, .queued)
    }

    func testDownloadQueueManagerBeginRunAttemptPersistsAttemptAndRunningState() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let manager = DownloadQueueManager(scheduler: scheduler)
        let job = DownloadJob(urls: ["https://example.com/managed"])
        try manager.enqueue(job)

        try manager.beginRunAttempt(jobID: job.id)

        let pending = try manager.fetchPendingJobs()
        XCTAssertEqual(pending.first?.job.id, job.id)
        XCTAssertEqual(pending.first?.attemptCount, 1)
        XCTAssertEqual(pending.first?.state, .downloading)
    }

    func testDownloadQueueManagerUsesStoreAsSourceOfTruthForRestore() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let manager = DownloadQueueManager(scheduler: scheduler)
        let job = DownloadJob(urls: ["https://example.com/restore"])
        try manager.enqueue(job)
        try manager.markCanceled(jobID: job.id)

        let pending = try manager.fetchPendingJobs()
        XCTAssertTrue(pending.isEmpty)
    }

    func testRemoveDelegatesToStoreDelete() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let job = DownloadJob(urls: ["https://example.com/remove"])
        try scheduler.enqueue(job)
        try scheduler.incrementAttempt(jobID: job.id)
        try scheduler.markFailed(jobID: job.id, message: "failed")

        XCTAssertNoThrow(try scheduler.remove(jobID: job.id))
        XCTAssertTrue(try scheduler.restorePendingQueueItems().isEmpty)

        try scheduler.enqueue(job)
        let pending = try scheduler.fetchPendingJobs()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending[0].attemptCount, 0)
    }

    func testDownloadQueueManagerPassThroughOperationsCoverLifecycleTransitions() throws {
        let store = try makeStore()
        let scheduler = QueueScheduler(store: store)
        let manager = DownloadQueueManager(scheduler: scheduler)

        let first = DownloadJob(urls: ["https://example.com/pass-through/first"])
        try manager.enqueue(first)
        XCTAssertEqual(try manager.fetchPendingJobs().count, 1)
        XCTAssertEqual(try manager.restorePendingQueueItems().first?.id, first.id)

        try manager.beginRunAttempt(jobID: first.id)
        XCTAssertEqual(try manager.fetchPendingJobs().first?.attemptCount, 1)
        XCTAssertEqual(try manager.fetchPendingJobs().first?.state, .downloading)

        try manager.markPostProcessing(jobID: first.id)
        XCTAssertEqual(try manager.fetchPendingJobs().first?.state, .postprocessing)

        try manager.markFailed(jobID: first.id, message: "transient failure")
        XCTAssertTrue(try manager.fetchPendingJobs().isEmpty)

        try manager.markQueuedIfAvailable(jobID: first.id)
        XCTAssertEqual(try manager.nextRunnableJob()?.job.id, first.id)

        try manager.markCompleted(jobID: first.id)
        XCTAssertTrue(try manager.fetchPendingJobs().isEmpty)

        let second = DownloadJob(urls: ["https://example.com/pass-through/second"])
        try manager.enqueue(second)
        try manager.markBlocked(jobID: second.id, message: "blocked")
        XCTAssertTrue(try manager.restorePendingQueueItems().isEmpty)

        let third = DownloadJob(urls: ["https://example.com/pass-through/third"])
        try manager.enqueue(third)
        try manager.markCanceled(jobID: third.id)
        XCTAssertTrue(try manager.fetchPendingJobs().isEmpty)
        try manager.remove(jobID: third.id)

        let fourth = DownloadJob(urls: ["https://example.com/pass-through/fourth"])
        try manager.enqueue(fourth)
        XCTAssertEqual(try manager.fetchPendingJobs().count, 1)
        try manager.clearAll()
        XCTAssertTrue(try manager.fetchPendingJobs().isEmpty)
        XCTAssertTrue(try manager.restorePendingQueueItems().isEmpty)
    }
}
