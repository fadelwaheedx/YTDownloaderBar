import XCTest
@testable import YT_Downloader

final class FormatInspectorServiceTests: XCTestCase {
    private func makeFixture(_ script: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("format-inspector-fixture-\(UUID().uuidString).sh")
        _ = FileManager.default.createFile(
            atPath: url.path,
            contents: Data(script.utf8),
            attributes: [.posixPermissions: 0o755]
        )
        return url
    }

    func testInspectParsesFormatsTable() async throws {
        let service = FormatInspectorService()
        let fixture = makeFixture("""
#!/bin/bash
cat <<'OUT'
ID  EXT   RESOLUTION FPS  NOTE
249 webm  audio only      tiny  53k
18  mp4   640x360    30   500k
137 mp4   1920x1080  30   4.3M
OUT
""")

        let options = try await service.inspect(url: "https://example.com/video", ytDlpURL: fixture)

        XCTAssertEqual(options.count, 3)
        XCTAssertEqual(options[0].formatID, "249")
        XCTAssertEqual(options[1].ext, "mp4")
        XCTAssertEqual(options[2].resolution, "1920x1080")
    }

    func testInspectFailsWhenYtDlpMissing() async {
        let service = FormatInspectorService()
        do {
            _ = try await service.inspect(url: "https://example.com/video", ytDlpURL: nil)
            XCTFail("Expected missing yt-dlp error")
        } catch {
            XCTAssertEqual(error as? FormatInspectorError, .ytDlpUnavailable)
        }
    }
}
