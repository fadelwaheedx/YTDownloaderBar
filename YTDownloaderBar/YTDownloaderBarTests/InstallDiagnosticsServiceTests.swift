import XCTest
@testable import YT_Downloader

final class InstallDiagnosticsServiceTests: XCTestCase {
    private let fileManager = FileManager.default

    func testStartAppendAndFinishWritesExpectedLogContents() throws {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("install-diagnostics-\(UUID().uuidString)", isDirectory: true)
        let logURL = root.appendingPathComponent("install.log")
        let service = InstallDiagnosticsService(logURL: logURL)

        service.startSession(header: "HEADER")
        service.append(line: "line-1")
        service.append(data: Data("line-2\n".utf8))
        service.finishSession()

        let contents = try String(contentsOf: logURL, encoding: .utf8)
        XCTAssertTrue(contents.contains("HEADER\n"))
        XCTAssertTrue(contents.contains("line-1\n"))
        XCTAssertTrue(contents.contains("line-2\n"))
    }

    func testAppendBeforeStartDoesNotCreateOutput() throws {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("install-diagnostics-prestart-\(UUID().uuidString)", isDirectory: true)
        let logURL = root.appendingPathComponent("install.log")
        let service = InstallDiagnosticsService(logURL: logURL)

        service.append(line: "should-not-write")
        service.finishSession()

        XCTAssertFalse(fileManager.fileExists(atPath: logURL.path))
    }
}
