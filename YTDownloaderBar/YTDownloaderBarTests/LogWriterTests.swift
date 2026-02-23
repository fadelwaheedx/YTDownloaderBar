import XCTest
@testable import YT_Downloader

final class LogWriterTests: XCTestCase {
    private let fileManager = FileManager.default

    func testAppendAndTailLineReturnsMostRecentEntry() throws {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("log-writer-\(UUID().uuidString)", isDirectory: true)
        let logURL = root.appendingPathComponent("run.log")
        let writer = try LogWriter(logURL: logURL)

        writer.append("first")
        writer.append("second")
        writer.append("third")

        XCTAssertEqual(writer.tailLine(), "third")
    }

    func testTailLineReturnsNilWhenFileCannotBeRead() throws {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("log-writer-missing-\(UUID().uuidString)", isDirectory: true)
        let logURL = root.appendingPathComponent("run.log")
        let writer = try LogWriter(logURL: logURL)
        writer.append("hello")
        try fileManager.removeItem(at: logURL)

        XCTAssertNil(writer.tailLine())
    }
}
