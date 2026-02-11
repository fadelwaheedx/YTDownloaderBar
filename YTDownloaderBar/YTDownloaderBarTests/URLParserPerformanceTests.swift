import XCTest
@testable import YT_Downloader

final class URLParserPerformanceTests: XCTestCase {
    func testSplitLargeInputPerformance() {
        let repeatedURL = "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
        let raw = Array(repeating: repeatedURL, count: 5_000).joined(separator: " \n ")

        measure {
            _ = URLParser.split(raw: raw)
        }
    }

    func testValidateLargeInputPerformance() {
        let urls = Array(repeating: "https://www.youtube.com/watch?v=0X-b60JjHU8", count: 10_000)

        measure {
            _ = URLParser.validate(urls)
        }
    }
}
