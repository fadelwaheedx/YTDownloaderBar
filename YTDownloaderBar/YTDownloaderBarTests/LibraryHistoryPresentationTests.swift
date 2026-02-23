import XCTest
@testable import YT_Downloader

final class LibraryHistoryPresentationTests: XCTestCase {
    private func makeEntry(
        finalFilePath: String? = nil,
        outputFolder: String = "/tmp/output",
        commandSummary: String? = nil
    ) -> DownloadHistoryEntry {
        DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_000_100),
            sourceURL: "https://example.com/video",
            outputFolder: outputFolder,
            finalFilePath: finalFilePath,
            lifecycleState: .completed,
            errorMessage: nil,
            commandSummary: commandSummary,
            durationSeconds: nil,
            fileSizeBytes: nil
        )
    }

    func testStatusLabelMapping() {
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.completed), "Completed")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.failed), "Failed")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.canceled), "Canceled")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.blocked), "Blocked")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.queued), "In flight")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.downloading), "In flight")
        XCTAssertEqual(LibraryHistoryPresentation.statusLabel(.postprocessing), "In flight")
    }

    func testSubtitlePathPrefersFinalFilePathWhenPresent() {
        let withFinal = makeEntry(finalFilePath: "/tmp/output/final.mp4", outputFolder: "/tmp/output")
        let withoutFinal = makeEntry(finalFilePath: nil, outputFolder: "/tmp/fallback")
        let withBlankFinal = makeEntry(finalFilePath: "", outputFolder: "/tmp/fallback-blank")

        XCTAssertEqual(LibraryHistoryPresentation.subtitlePath(for: withFinal), "/tmp/output/final.mp4")
        XCTAssertEqual(LibraryHistoryPresentation.subtitlePath(for: withoutFinal), "/tmp/fallback")
        XCTAssertEqual(LibraryHistoryPresentation.subtitlePath(for: withBlankFinal), "/tmp/fallback-blank")
    }

    func testHasCopyableCommandRequiresNonEmptyCommandSummary() {
        XCTAssertFalse(LibraryHistoryPresentation.hasCopyableCommand(makeEntry(commandSummary: nil)))
        XCTAssertFalse(LibraryHistoryPresentation.hasCopyableCommand(makeEntry(commandSummary: "")))
        XCTAssertTrue(LibraryHistoryPresentation.hasCopyableCommand(makeEntry(commandSummary: "yt-dlp --version")))
    }
}
