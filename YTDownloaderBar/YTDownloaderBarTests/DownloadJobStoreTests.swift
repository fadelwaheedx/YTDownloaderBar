import XCTest
@testable import YT_Downloader

final class DownloadJobStoreTests: XCTestCase {
    private func makeStore() throws -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("download-job-store-")
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("sqlite")
        return try DownloadJobStore(databaseURL: dbURL)
    }

    func testEnqueueAndFetchPendingJobs() throws {
        let store = try makeStore()
        let job = DownloadJob(urls: ["https://example.com/video"])

        try store.enqueue(job)

        let pending = try store.fetchPendingJobs()
        XCTAssertEqual(pending.count, 1)
        XCTAssertEqual(pending.first?.job.id, job.id)
        XCTAssertEqual(pending.first?.state, .queued)
    }

    func testCompletedJobsAreNotPending() throws {
        let store = try makeStore()
        let job = DownloadJob(urls: ["https://example.com/video"])
        try store.enqueue(job)
        try store.updateState(jobID: job.id, state: .preparing, lastError: nil)
        try store.updateState(jobID: job.id, state: .downloading, lastError: nil)
        try store.updateState(jobID: job.id, state: .postprocessing, lastError: nil)
        try store.updateState(jobID: job.id, state: .completed, lastError: nil)

        let pending = try store.fetchPendingJobs()
        XCTAssertTrue(pending.isEmpty)
    }

    func testInvalidTransitionIsRejected() throws {
        let store = try makeStore()
        let job = DownloadJob(urls: ["https://example.com/video"])
        try store.enqueue(job)

        XCTAssertThrowsError(try store.updateState(jobID: job.id, state: .completed, lastError: nil)) { error in
            guard case DownloadJobStoreError.invalidTransition(let from, let to) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
            XCTAssertEqual(from, .queued)
            XCTAssertEqual(to, .completed)
        }
    }

    func testTelemetryCounterIncrements() throws {
        let store = try makeStore()

        try store.incrementTelemetryCounter(named: "engine_update_failure")
        try store.incrementTelemetryCounter(named: "engine_update_failure")

        let counters = try store.fetchTelemetryCounters()
        XCTAssertEqual(counters["engine_update_failure"], 2)
    }

    func testEnqueueSanitizesSensitivePayloadWhenHidePersonalInformationEnabled() throws {
        let store = try makeStore()
        var job = DownloadJob(urls: ["https://example.com/private/video?token=secret"])
        job.hidePersonalInformation = true
        job.outputFolder = "/Users/fadelwaheed/PrivateDownloads"
        job.cookiesFilePath = "/Users/fadelwaheed/cookies.txt"
        job.proxyPassword = "top-secret"
        job.extraYtDlpArguments = "--cookies /Users/fadelwaheed/cookies.txt --add-header Authorization:Bearer secret"

        try store.enqueue(job)

        let pending = try store.fetchPendingJobs()
        guard let saved = pending.first?.job else {
            XCTFail("Expected queued job")
            return
        }

        XCTAssertEqual(saved.urls, job.urls)
        XCTAssertEqual(saved.outputFolder, job.outputFolder)
        XCTAssertNil(saved.cookiesFilePath)
        XCTAssertEqual(saved.extraYtDlpArguments, "")
        XCTAssertEqual(saved.proxyPassword, "")
        XCTAssertEqual(saved.redactedSecretsForPersistence, true)
    }

    func testEnqueuePreservesProxyPasswordWhenRedactionDisabled() throws {
        let store = try makeStore()
        var job = DownloadJob(urls: ["https://example.com/video"])
        job.hidePersonalInformation = false
        job.proxyPassword = "proxy-secret"

        try store.enqueue(job)

        let pending = try store.fetchPendingJobs()
        guard let saved = pending.first?.job else {
            XCTFail("Expected queued job")
            return
        }
        XCTAssertEqual(saved.proxyPassword, "proxy-secret")
        XCTAssertNotEqual(saved.redactedSecretsForPersistence, true)
    }
}
