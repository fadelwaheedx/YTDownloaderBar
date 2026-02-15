import XCTest
@testable import YT_Downloader

final class ToolLocatorTests: XCTestCase {
    func testLocateThrowsWhenYTDlpMissing() {
        let locator = ToolLocator(scanOverride: {
            (ytDlp: nil, ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        })

        XCTAssertThrowsError(try locator.locate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("yt-dlp"))
        }
    }

    func testLocateThrowsWhenFFmpegMissing() {
        let locator = ToolLocator(scanOverride: {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        })

        XCTAssertThrowsError(try locator.locate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("ffmpeg"))
        }
    }

    func testLocateReturnsRequiredAndOptionalToolsWhenPresent() throws {
        let yt = URL(fileURLWithPath: "/usr/bin/true")
        let ff = URL(fileURLWithPath: "/usr/bin/true")
        let aria = URL(fileURLWithPath: "/usr/bin/true")
        let locator = ToolLocator(scanOverride: {
            (ytDlp: yt, ffmpeg: ff, aria2c: aria)
        })

        let tools = try locator.locate()
        XCTAssertEqual(tools.ytDlp.path, yt.path)
        XCTAssertEqual(tools.ffmpeg?.path, ff.path)
        XCTAssertEqual(tools.aria2c?.path, aria.path)
    }
}
