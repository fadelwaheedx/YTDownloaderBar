import XCTest
@testable import YT_Downloader

final class SafetyRulesCSVParserTests: XCTestCase {
    func testParseTrimsAndDropsEmptyValues() {
        let parsed = SafetyRulesCSVParser.parse(" youtube.com,  ,example.com ,,  shorts.youtube.com ")
        XCTAssertEqual(parsed, ["youtube.com", "example.com", "shorts.youtube.com"])
    }

    func testParseReturnsEmptyForWhitespaceOnlyInput() {
        let parsed = SafetyRulesCSVParser.parse("   ,  , \n")
        XCTAssertTrue(parsed.isEmpty)
    }
}
