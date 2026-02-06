import XCTest
@testable import YT_Downloader

final class URLParserTests: XCTestCase {
    func testSplit() {
        let raw = "https://a.com\nhttps://b.com  https://c.com"
        let urls = URLParser.split(raw: raw)
        XCTAssertEqual(urls, ["https://a.com", "https://b.com", "https://c.com"])
    }

    func testSplitEmptyInput() {
        XCTAssertEqual(URLParser.split(raw: "   \n\t  "), [])
    }

    func testValidate() {
        XCTAssertTrue(URLParser.validate(["https://a.com", "http://b.com"]))
        XCTAssertFalse(URLParser.validate(["not-a-url"]))
    }

    func testValidateAllowsOtherSchemes() {
        XCTAssertTrue(URLParser.validate(["ftp://example.com/file"]))
    }
}
