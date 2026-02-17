import XCTest
@testable import YT_Downloader

final class DownloadHistoryStoreTests: XCTestCase {
    func testAppendAndLoadKeepsMostRecentFirst() {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-tests-\(UUID().uuidString)")
            .appendingPathExtension("json")
        let store = DownloadHistoryStore(maxItems: 10, fileURL: fileURL)

        let first = DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 10),
            finishedAt: Date(timeIntervalSince1970: 20),
            sourceURL: "https://example.com/a",
            outputFolder: "/tmp",
            finalFilePath: "/tmp/a.mp4",
            lifecycleState: .completed,
            errorMessage: nil,
            commandSummary: "yt-dlp ...",
            durationSeconds: nil,
            fileSizeBytes: nil
        )
        let second = DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 30),
            finishedAt: Date(timeIntervalSince1970: 40),
            sourceURL: "https://example.com/b",
            outputFolder: "/tmp",
            finalFilePath: "/tmp/b.mp4",
            lifecycleState: .failed,
            errorMessage: "failed",
            commandSummary: "yt-dlp ...",
            durationSeconds: nil,
            fileSizeBytes: nil
        )

        store.append(first)
        store.append(second)
        let loaded = store.load()

        XCTAssertEqual(loaded.count, 2)
        XCTAssertEqual(loaded.first?.id, second.id)
        XCTAssertEqual(loaded.last?.id, first.id)
    }

    func testAppendDeduplicatesByJobID() {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-tests-\(UUID().uuidString)")
            .appendingPathExtension("json")
        let store = DownloadHistoryStore(maxItems: 10, fileURL: fileURL)
        let id = UUID()

        let first = DownloadHistoryEntry(
            id: id,
            createdAt: Date(timeIntervalSince1970: 10),
            finishedAt: Date(timeIntervalSince1970: 20),
            sourceURL: "https://example.com/a",
            outputFolder: "/tmp",
            finalFilePath: nil,
            lifecycleState: .failed,
            errorMessage: "first",
            commandSummary: nil,
            durationSeconds: nil,
            fileSizeBytes: nil
        )
        let second = DownloadHistoryEntry(
            id: id,
            createdAt: Date(timeIntervalSince1970: 10),
            finishedAt: Date(timeIntervalSince1970: 40),
            sourceURL: "https://example.com/a",
            outputFolder: "/tmp",
            finalFilePath: "/tmp/a.mp4",
            lifecycleState: .completed,
            errorMessage: nil,
            commandSummary: "yt-dlp ...",
            durationSeconds: nil,
            fileSizeBytes: nil
        )

        store.append(first)
        store.append(second)
        let loaded = store.load()

        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.lifecycleState, .completed)
        XCTAssertEqual(loaded.first?.finalFilePath, "/tmp/a.mp4")
    }

    func testClearRemovesAllEntries() {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-tests-\(UUID().uuidString)")
            .appendingPathExtension("json")
        let store = DownloadHistoryStore(maxItems: 10, fileURL: fileURL)

        let entry = DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(),
            finishedAt: Date(),
            sourceURL: "https://example.com/a",
            outputFolder: "/tmp",
            finalFilePath: nil,
            lifecycleState: .completed,
            errorMessage: nil,
            commandSummary: nil,
            durationSeconds: nil,
            fileSizeBytes: nil
        )
        store.append(entry)
        XCTAssertEqual(store.load().count, 1)
        store.clear()
        XCTAssertTrue(store.load().isEmpty)
    }
}
