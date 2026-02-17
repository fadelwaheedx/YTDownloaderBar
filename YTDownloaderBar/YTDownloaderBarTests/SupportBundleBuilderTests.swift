import XCTest
@testable import YT_Downloader

final class SupportBundleBuilderTests: XCTestCase {
    func testExportBundleCreatesRedactedArtifacts() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("support-bundle-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let installLogURL = root.appendingPathComponent("install.log")
        let runLogURL = root.appendingPathComponent("run.log")

        try "Authorization: Bearer secret https://example.com/path token=abc123".write(to: installLogURL, atomically: true, encoding: .utf8)
        try "--proxy http://user:pass@127.0.0.1:8080 /Users/fadelwaheed/private".write(to: runLogURL, atomically: true, encoding: .utf8)

        let builder = SupportBundleBuilder(
            fileManager: .default,
            nowProvider: { Date(timeIntervalSince1970: 0) },
            redactor: LogRedactor()
        )
        let request = SupportBundleRequest(
            debugInfoPayload: "cookies=/Users/fadelwaheed/private/cookies.txt",
            installLogURL: installLogURL,
            runLogURL: runLogURL,
            maximumFileBytes: 20_000
        )

        let bundleURL = try builder.exportBundle(request: request)
        let debugInfo = try String(contentsOf: bundleURL.appendingPathComponent("debug-info.txt"))
        let copiedInstallLog = try String(contentsOf: bundleURL.appendingPathComponent("install.log"))
        let copiedRunLog = try String(contentsOf: bundleURL.appendingPathComponent("yt-dlp.log"))

        XCTAssertFalse(debugInfo.contains("/Users/fadelwaheed/private/cookies.txt"))
        XCTAssertTrue(debugInfo.contains("cookies=<redacted>"))

        XCTAssertFalse(copiedInstallLog.localizedCaseInsensitiveContains("secret"))
        XCTAssertFalse(copiedInstallLog.contains("https://example.com/path"))
        XCTAssertFalse(copiedInstallLog.contains("abc123"))
        XCTAssertTrue(copiedInstallLog.contains("Authorization: <redacted>"))
        XCTAssertTrue(copiedInstallLog.contains("<redacted-url>"))
        XCTAssertTrue(copiedInstallLog.contains("token=<redacted>"))

        XCTAssertFalse(copiedRunLog.contains("user:pass@"))
        XCTAssertFalse(copiedRunLog.contains("/Users/fadelwaheed/private"))
        XCTAssertTrue(copiedRunLog.contains("<redacted-url>"))
        XCTAssertTrue(copiedRunLog.contains("/Users/<redacted>"))
    }

    func testExportBundleTruncatesLargeFiles() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("support-bundle-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let installLogURL = root.appendingPathComponent("install.log")
        let veryLarge = String(repeating: "line-with-token=abc123\n", count: 10_000)
        try veryLarge.write(to: installLogURL, atomically: true, encoding: .utf8)

        let builder = SupportBundleBuilder(
            fileManager: .default,
            nowProvider: { Date(timeIntervalSince1970: 1) },
            redactor: LogRedactor()
        )
        let bundleURL = try builder.exportBundle(
            request: SupportBundleRequest(
                debugInfoPayload: "ok",
                installLogURL: installLogURL,
                runLogURL: nil,
                maximumFileBytes: 8_192
            )
        )

        let copiedInstallLog = try String(contentsOf: bundleURL.appendingPathComponent("install.log"))
        XCTAssertTrue(copiedInstallLog.hasPrefix("[truncated]"))
        XCTAssertFalse(copiedInstallLog.contains("abc123"))
    }
}
