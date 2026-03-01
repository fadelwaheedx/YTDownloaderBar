import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelSitesProfilesTests: XCTestCase {
    private func makeHistoryStore() -> DownloadHistoryStore {
        DownloadHistoryStore(
            maxItems: 200,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("sites-sc03-history-\(UUID().uuidString).json")
        )
    }

    private func makeIsolatedJobStore(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("sites-sc03-queue-\(UUID().uuidString).sqlite3")
        do {
            return try DownloadJobStore(databaseURL: dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            return try! DownloadJobStore(
                databaseURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("sites-sc03-queue-fallback-\(UUID().uuidString).sqlite3")
            )
        }
    }

    private func makeViewModel(historyStore: DownloadHistoryStore) -> AppViewModel {
        let suite = "AppViewModelSitesProfilesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)

        let locator = ToolLocator(
            scanOverride: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            }
        )
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })

        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            historyStore: historyStore,
            jobStore: makeIsolatedJobStore()
        )
    }

    private func makeEntry(
        sourceURL: String,
        state: DownloadJobLifecycleState = .completed
    ) -> DownloadHistoryEntry {
        DownloadHistoryEntry(
            id: UUID(),
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: Date(timeIntervalSince1970: 1_700_000_100),
            sourceURL: sourceURL,
            outputFolder: "/tmp/output",
            finalFilePath: nil,
            lifecycleState: state,
            errorMessage: nil,
            commandSummary: nil,
            durationSeconds: nil,
            fileSizeBytes: nil
        )
    }

    func testRecentSiteDomainsAreDedupedLowercasedAndSorted() {
        let historyStore = makeHistoryStore()
        historyStore.append(makeEntry(sourceURL: "https://YouTube.com/watch?v=1"))
        historyStore.append(makeEntry(sourceURL: "https://youtube.com/watch?v=2"))
        historyStore.append(makeEntry(sourceURL: "https://Example.com/video"))
        historyStore.append(makeEntry(sourceURL: "https://vimeo.com/clip"))
        historyStore.append(makeEntry(sourceURL: "not-a-url"))
        let viewModel = makeViewModel(historyStore: historyStore)

        XCTAssertEqual(viewModel.recentSiteDomains, ["example.com", "vimeo.com", "youtube.com"])
    }

    func testAllowDomainInStrictAddsOnlyOnceCaseInsensitiveAndIgnoresBlank() {
        let historyStore = makeHistoryStore()
        let viewModel = makeViewModel(historyStore: historyStore)

        viewModel.allowDomainInStrict("YouTube.com")
        viewModel.allowDomainInStrict(" youtube.com ")
        viewModel.allowDomainInStrict("   ")

        XCTAssertEqual(viewModel.settingsStore.model.safetyPolicy.allowlistDomains, ["youtube.com"])
    }

    func testUpsertAndRemoveSiteProfileViaViewModel() {
        let historyStore = makeHistoryStore()
        let viewModel = makeViewModel(historyStore: historyStore)

        let saved = viewModel.upsertSiteProfile(
            domain: "YouTube.com",
            preset: .bestQuality,
            playlistMode: .full,
            subtitleLanguage: "en",
            preferredFormatSelector: "137+140",
            preferredFormatSort: "res,br"
        )

        XCTAssertTrue(saved)
        XCTAssertEqual(viewModel.siteProfiles.count, 1)
        XCTAssertEqual(viewModel.siteProfiles.first?.domain, "youtube.com")
        XCTAssertEqual(viewModel.siteProfiles.first?.defaultPreset, .bestQuality)

        let removed = viewModel.removeSiteProfile(domain: "youtube.com")
        XCTAssertTrue(removed)
        XCTAssertTrue(viewModel.siteProfiles.isEmpty)
    }

    func testSupportedSiteHealthHintsReflectHistoryAndFavorites() {
        let historyStore = makeHistoryStore()
        historyStore.append(makeEntry(sourceURL: "https://example.com/video-1", state: .completed))
        historyStore.append(makeEntry(sourceURL: "https://example.com/video-2", state: .completed))
        historyStore.append(makeEntry(sourceURL: "https://bad.com/video-1", state: .failed))
        historyStore.append(makeEntry(sourceURL: "https://bad.com/video-2", state: .failed))
        let viewModel = makeViewModel(historyStore: historyStore)

        XCTAssertTrue(viewModel.upsertSiteProfile(
            domain: "example.com",
            preset: .balanced,
            playlistMode: .full,
            subtitleLanguage: nil,
            preferredFormatSelector: nil,
            preferredFormatSort: nil
        ))

        let hints = viewModel.supportedSiteHealthHints
        XCTAssertEqual(hints.map(\.domain), ["example.com", "bad.com"])
        XCTAssertTrue(hints[0].isFavorite)
        XCTAssertEqual(hints[0].status, .healthy)
        XCTAssertEqual(hints[1].status, .failing)
    }

    func testFilteredSupportedSiteHealthHintsMatchesDomainAndStatus() {
        let historyStore = makeHistoryStore()
        historyStore.append(makeEntry(sourceURL: "https://youtube.com/watch?v=1", state: .failed))
        historyStore.append(makeEntry(sourceURL: "https://youtube.com/watch?v=2", state: .completed))
        historyStore.append(makeEntry(sourceURL: "https://vimeo.com/clip", state: .completed))
        let viewModel = makeViewModel(historyStore: historyStore)

        let byDomain = viewModel.filteredSupportedSiteHealthHints(query: "youtube")
        XCTAssertEqual(byDomain.map(\.domain), ["youtube.com"])

        let byStatus = viewModel.filteredSupportedSiteHealthHints(query: "degraded")
        XCTAssertEqual(byStatus.map(\.domain), ["youtube.com"])
    }
}
