import XCTest
@testable import YT_Downloader

final class SitePreflightServiceTests: XCTestCase {
    func testHeuristicProbeDetectsPlaylistFromListQuery() async {
        let service = SitePreflightService()
        let snapshot = await service.probe(
            url: "https://www.youtube.com/playlist?list=PL123456",
            ytDlpURL: nil
        )

        XCTAssertTrue(snapshot.isPlaylistDetected)
        XCTAssertEqual(snapshot.confidence, .unknown)
        XCTAssertEqual(snapshot.domain, "www.youtube.com")
    }

    func testHeuristicProbeDetectsLiveFromPath() async {
        let service = SitePreflightService()
        let snapshot = await service.probe(
            url: "https://www.twitch.tv/somechannel/live",
            ytDlpURL: nil
        )

        XCTAssertTrue(snapshot.isLive)
        XCTAssertEqual(snapshot.confidence, .unknown)
    }
}
