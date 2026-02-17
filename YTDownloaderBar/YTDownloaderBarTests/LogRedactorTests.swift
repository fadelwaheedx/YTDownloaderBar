import XCTest
@testable import YT_Downloader

final class LogRedactorTests: XCTestCase {
    func testRedactRemovesSensitiveTokensAndPaths() {
        let redactor = LogRedactor()
        let input = """
        Authorization: Bearer secret-token
        --proxy http://user:pass@127.0.0.1:8080
        cookies=/Users/fadelwaheed/private/cookies.txt
        https://example.com/watch?v=secret
        """

        let output = redactor.redact(input)

        XCTAssertFalse(output.localizedCaseInsensitiveContains("secret-token"))
        XCTAssertFalse(output.contains("user:pass@"))
        XCTAssertFalse(output.contains("/Users/fadelwaheed/private/cookies.txt"))
        XCTAssertFalse(output.contains("https://example.com/watch?v=secret"))
        XCTAssertTrue(output.contains("Authorization: <redacted>"))
        XCTAssertTrue(output.contains("cookies=<redacted>"))
        XCTAssertTrue(output.contains("<redacted-url>"))
    }

    func testRedactLeavesNonSensitiveContent() {
        let redactor = LogRedactor()
        let input = "download:dl=123:tot=456:eta=10:spd=20:pc=10%"
        let output = redactor.redact(input)
        XCTAssertEqual(output, input)
    }
}
