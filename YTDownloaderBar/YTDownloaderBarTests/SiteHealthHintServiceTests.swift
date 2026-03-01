import XCTest
@testable import YT_Downloader

final class SiteHealthHintServiceTests: XCTestCase {
    private func makeEntry(
        sourceURL: String,
        state: DownloadJobLifecycleState,
        finishedAt: TimeInterval
    ) -> DownloadHistoryEntry {
        DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: finishedAt - 30),
            finishedAt: Date(timeIntervalSince1970: finishedAt),
            sourceURL: sourceURL,
            outputFolder: "/tmp/out",
            finalFilePath: nil,
            lifecycleState: state,
            errorMessage: state == .failed ? "failed" : nil,
            commandSummary: nil,
            durationSeconds: 30,
            fileSizeBytes: nil
        )
    }

    func testDeriveHintsBuildsStatusAndFavorites() {
        let service = SiteHealthHintService(minimumSignalRuns: 2)
        let entries = [
            makeEntry(sourceURL: "https://example.com/a", state: .completed, finishedAt: 1_700_000_100),
            makeEntry(sourceURL: "https://example.com/b", state: .completed, finishedAt: 1_700_000_200),
            makeEntry(sourceURL: "https://bad.com/a", state: .failed, finishedAt: 1_700_000_300),
            makeEntry(sourceURL: "https://bad.com/b", state: .failed, finishedAt: 1_700_000_400),
            makeEntry(sourceURL: "https://youtube.com/a", state: .completed, finishedAt: 1_700_000_500),
            makeEntry(sourceURL: "https://youtube.com/b", state: .failed, finishedAt: 1_700_000_600),
            makeEntry(sourceURL: "https://onlycancel.com/a", state: .canceled, finishedAt: 1_700_000_700)
        ]

        let hints = service.deriveHints(
            from: entries,
            favoriteDomains: ["example.com"]
        )

        XCTAssertEqual(hints.map(\.domain), ["example.com", "bad.com", "youtube.com", "onlycancel.com"])
        XCTAssertEqual(hints[0].status, .healthy)
        XCTAssertTrue(hints[0].isFavorite)
        XCTAssertEqual(hints[1].status, .failing)
        XCTAssertEqual(hints[2].status, .degraded)
        XCTAssertEqual(hints[3].status, .unknown)
    }

    func testDeriveHintsIgnoresInvalidURLsAndNormalizesFavoriteDomains() {
        let service = SiteHealthHintService(minimumSignalRuns: 2)
        let entries = [
            makeEntry(sourceURL: "not-a-url", state: .completed, finishedAt: 1_700_001_000),
            makeEntry(sourceURL: "https://YouTube.com/watch?v=1", state: .completed, finishedAt: 1_700_001_100)
        ]

        let hints = service.deriveHints(
            from: entries,
            favoriteDomains: ["  YouTube.com  "]
        )

        XCTAssertEqual(hints.count, 1)
        XCTAssertEqual(hints.first?.domain, "youtube.com")
        XCTAssertTrue(hints.first?.isFavorite == true)
    }
}
