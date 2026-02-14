import XCTest
@testable import YT_Downloader

final class EngineUpdateServiceTests: XCTestCase {
    func testBuildReleaseRequestSetsIfNoneMatch() throws {
        let service = EngineUpdateService(
            fileManager: .default,
            urlSession: .shared,
            manifestVerifier: try EngineManifestVerifier(manifestData: Data("{\"generatedAt\":\"2026-02-13T00:00:00Z\",\"channels\":[]}".utf8)),
            installCoordinator: EngineInstallCoordinator(),
            nowProvider: Date.init
        )

        let request = try service.buildLatestReleaseRequest(channel: .stable, etag: "\"abc\"")

        XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "\"abc\"")
        XCTAssertEqual(request.httpMethod, "GET")
    }

    func testBackoffDelayIncreasesWithAttempts() {
        XCTAssertEqual(EngineUpdateService.backoffDelay(for: 0), 0)
        XCTAssertGreaterThan(EngineUpdateService.backoffDelay(for: 2), EngineUpdateService.backoffDelay(for: 1))
        XCTAssertLessThanOrEqual(EngineUpdateService.backoffDelay(for: 20), 600)
    }
}
