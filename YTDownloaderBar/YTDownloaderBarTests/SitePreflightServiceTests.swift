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

    func testProbeParsesStructuredSnapshotFromJSONOutput() async {
        let service = SitePreflightService()
        let fixture = makeProbeFixture(
            """
            #!/bin/bash
            cat <<'JSON'
            {"extractor":"youtube","extractor_key":"Youtube","webpage_url_domain":"youtube.com","formats":[{"vcodec":"avc1","acodec":"none"},{"vcodec":"none","acodec":"mp4a.40.2"}],"subtitles":{"en":[{"ext":"vtt"}]},"automatic_captions":{"en":[{"ext":"vtt"}]},"chapters":[{"title":"Intro"}],"thumbnails":[{"id":"0"}],"_type":"playlist","playlist_count":"42","is_live":true,"availability":"private","title":"Sample title","description":"Sample description","tags":["tag-a","tag-b"],"age_limit":"18"}
            JSON
            """
        )

        let snapshot = await service.probe(
            url: "https://youtu.be/dQw4w9WgXcQ",
            ytDlpURL: fixture
        )

        XCTAssertEqual(snapshot.confidence, .high)
        XCTAssertEqual(snapshot.siteName, "youtube")
        XCTAssertEqual(snapshot.extractorKey, "Youtube")
        XCTAssertEqual(snapshot.domain, "youtube.com")
        XCTAssertTrue(snapshot.isPlaylistDetected)
        XCTAssertEqual(snapshot.playlistCount, 42)
        XCTAssertTrue(snapshot.isLive)
        XCTAssertTrue(snapshot.hasFormats)
        XCTAssertTrue(snapshot.hasSeparateAV)
        XCTAssertTrue(snapshot.hasSubtitles)
        XCTAssertTrue(snapshot.hasAutoCaptions)
        XCTAssertTrue(snapshot.hasChapters)
        XCTAssertTrue(snapshot.hasThumbnails)
        XCTAssertTrue(snapshot.hasMetadataFields)
        XCTAssertTrue(snapshot.authLikelyRequired)
        XCTAssertEqual(snapshot.ageLimit, 18)
        XCTAssertEqual(snapshot.tags, ["tag-a", "tag-b"])
    }

    func testProbeFallsBackToHeuristicWhenJSONIsInvalid() async {
        let service = SitePreflightService()
        let fixture = makeProbeFixture(
            """
            #!/bin/bash
            echo "not-json"
            """
        )

        let snapshot = await service.probe(
            url: "https://example.com/video?id=1",
            ytDlpURL: fixture
        )

        XCTAssertEqual(snapshot.confidence, .unknown)
        XCTAssertEqual(snapshot.domain, "example.com")
        XCTAssertFalse(snapshot.isPlaylistDetected)
    }

    func testProbeFallsBackToHeuristicAfterTimeout() async {
        let service = SitePreflightService(timeoutSeconds: 0.05)
        let fixture = makeProbeFixture(
            """
            #!/bin/bash
            sleep 2
            echo "{\"extractor\":\"timeout\"}"
            """
        )

        let snapshot = await service.probe(
            url: "https://example.com/playlist?list=abc",
            ytDlpURL: fixture
        )

        XCTAssertEqual(snapshot.confidence, .unknown)
        XCTAssertTrue(snapshot.isPlaylistDetected)
        XCTAssertEqual(snapshot.domain, "example.com")
    }

    func testProbeDerivesDomainAndPlaylistCountFromFallbackFields() async {
        let service = SitePreflightService()
        let fixture = makeProbeFixture(
            """
            #!/bin/bash
            cat <<'JSON'
            {"extractor":"generic","extractor_key":"Generic","webpage_url":"https://Sub.Example.com/watch","n_entries":"3","entries":[{"id":"a"},{"id":"b"},{"id":"c"}],"formats":[{"vcodec":"avc1","acodec":"mp4a.40.2"}],"live_status":"not_live","availability":"public"}
            JSON
            """
        )

        let snapshot = await service.probe(
            url: "https://fallback.example/unused",
            ytDlpURL: fixture
        )

        XCTAssertEqual(snapshot.domain, "sub.example.com")
        XCTAssertTrue(snapshot.isPlaylistDetected)
        XCTAssertEqual(snapshot.playlistCount, 3)
        XCTAssertTrue(snapshot.hasFormats)
        XCTAssertFalse(snapshot.hasSeparateAV)
        XCTAssertFalse(snapshot.isLive)
        XCTAssertFalse(snapshot.authLikelyRequired)
    }

    func testProbeUsesStdoutJSONWhenStderrContainsNoise() async {
        let service = SitePreflightService()
        let fixture = makeProbeFixture(
            """
            #!/bin/bash
            echo "WARNING: noisy stderr line" 1>&2
            echo '{"extractor":"youtube","extractor_key":"Youtube","webpage_url_domain":"www.youtube.com","formats":[{"vcodec":"avc1","acodec":"mp4a.40.2"}]}'
            """
        )

        let snapshot = await service.probe(
            url: "https://www.youtube.com/watch?v=abc123",
            ytDlpURL: fixture
        )

        XCTAssertEqual(snapshot.confidence, .high)
        XCTAssertEqual(snapshot.domain, "www.youtube.com")
        XCTAssertEqual(snapshot.extractorKey, "Youtube")
        XCTAssertTrue(snapshot.hasFormats)
    }

    private func makeProbeFixture(_ script: String, file: StaticString = #filePath, line: UInt = #line) -> URL {
        let targetURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("yt-dlp-preflight-fixture-\(UUID().uuidString).sh")
        let created = FileManager.default.createFile(
            atPath: targetURL.path,
            contents: Data(script.utf8),
            attributes: [.posixPermissions: 0o755]
        )
        guard created else {
            XCTFail("Failed to create preflight fixture", file: file, line: line)
            return URL(fileURLWithPath: "/usr/bin/false")
        }
        return targetURL
    }
}
