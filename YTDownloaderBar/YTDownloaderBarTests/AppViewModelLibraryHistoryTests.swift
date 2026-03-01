import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelLibraryHistoryTests: XCTestCase {
    private func makeHistoryStore() -> DownloadHistoryStore {
        DownloadHistoryStore(
            maxItems: 200,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("history-sc02-\(UUID().uuidString).json")
        )
    }

    private func makeIsolatedJobStore(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-sc02-\(UUID().uuidString).sqlite3")
        do {
            return try DownloadJobStore(databaseURL: dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            return try! DownloadJobStore(
                databaseURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("queue-sc02-fallback-\(UUID().uuidString).sqlite3")
            )
        }
    }

    private func makeViewModel(
        historyStore: DownloadHistoryStore,
        configureSettings: ((inout SettingsModel) -> Void)? = nil,
        historyURLOpener: @escaping (URL) -> Void = { _ in },
        historyClipboardWriter: @escaping (String) -> Void = { _ in }
    ) -> AppViewModel {
        let suite = "AppViewModelLibraryHistoryTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        if let configureSettings {
            var model = settings.model
            configureSettings(&model)
            settings.model = model
        }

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
            historyURLOpener: historyURLOpener,
            historyClipboardWriter: historyClipboardWriter,
            jobStore: makeIsolatedJobStore()
        )
    }

    private func makeEntry(
        id: UUID = UUID(),
        sourceURL: String,
        outputFolder: String,
        finalFilePath: String? = nil,
        lifecycleState: DownloadJobLifecycleState = .completed,
        errorMessage: String? = nil,
        commandSummary: String? = nil,
        finishedAt: Date = Date(timeIntervalSince1970: 1_700_000_100)
    ) -> DownloadHistoryEntry {
        DownloadHistoryEntry(
            id: id,
            createdAt: Date(timeIntervalSince1970: 1_700_000_000),
            finishedAt: finishedAt,
            sourceURL: sourceURL,
            outputFolder: outputFolder,
            finalFilePath: finalFilePath,
            lifecycleState: lifecycleState,
            errorMessage: errorMessage,
            commandSummary: commandSummary,
            durationSeconds: nil,
            fileSizeBytes: nil
        )
    }

    func testFilteredHistoryEntriesMatchesSourceOutputFilePathAndError() {
        let historyStore = makeHistoryStore()
        let entryByURL = makeEntry(
            sourceURL: "https://www.youtube.com/watch?v=abc123",
            outputFolder: "/Users/test/Video Downloads"
        )
        let entryByPath = makeEntry(
            sourceURL: "https://vimeo.com/123456",
            outputFolder: "/Users/test/Media",
            finalFilePath: "/tmp/Downloads/Final-Cut.mp4"
        )
        let entryByError = makeEntry(
            sourceURL: "https://example.com/video",
            outputFolder: "/tmp/archive",
            lifecycleState: .failed,
            errorMessage: "Network timeout while downloading"
        )
        historyStore.append(entryByURL)
        historyStore.append(entryByPath)
        historyStore.append(entryByError)

        let viewModel = makeViewModel(historyStore: historyStore)

        XCTAssertEqual(viewModel.historyEntries.count, 3)
        XCTAssertEqual(viewModel.filteredHistoryEntries(query: "youtube").count, 1)
        XCTAssertEqual(viewModel.filteredHistoryEntries(query: "final-cut.mp4").count, 1)
        XCTAssertEqual(viewModel.filteredHistoryEntries(query: "NETWORK TIMEOUT").count, 1)
        XCTAssertEqual(viewModel.filteredHistoryEntries(query: "  ").count, 3)
    }

    func testFilteredHistoryEntriesHandlesLargeHistorySetWithoutDroppingMatches() {
        let historyStore = makeHistoryStore()
        for index in 0..<300 {
            historyStore.append(
                makeEntry(
                    sourceURL: "https://example.com/video-\(index)",
                    outputFolder: "/tmp/archive-\(index)"
                )
            )
        }
        historyStore.append(
            makeEntry(
                sourceURL: "https://www.youtube.com/watch?v=needle",
                outputFolder: "/tmp/needle-output"
            )
        )
        let viewModel = makeViewModel(historyStore: historyStore)

        // Force load all pages for testing
        while viewModel.hasMoreHistory {
            viewModel.loadMoreHistory()
        }

        XCTAssertEqual(viewModel.historyEntries.count, 200)
        XCTAssertEqual(viewModel.filteredHistoryEntries(query: "needle").count, 1)
    }

    func testClearHistoryRemovesEntriesAndBackedStoreRows() {
        let historyStore = makeHistoryStore()
        historyStore.append(
            makeEntry(
                sourceURL: "https://www.youtube.com/watch?v=abc123",
                outputFolder: "/tmp/sc02"
            )
        )
        let viewModel = makeViewModel(historyStore: historyStore)

        XCTAssertEqual(viewModel.historyEntries.count, 1)
        XCTAssertEqual(historyStore.load().count, 1)

        viewModel.clearHistory()

        XCTAssertTrue(viewModel.historyEntries.isEmpty)
        XCTAssertTrue(historyStore.load().isEmpty)
    }

    func testClearHistoryFailureSurfacesDiskErrorCategory() {
        let historyStore = DownloadHistoryStore(
            maxItems: 200,
            fileURL: URL(fileURLWithPath: "/dev/null").appendingPathComponent("history.json")
        )
        let viewModel = makeViewModel(historyStore: historyStore)

        viewModel.clearHistory()

        XCTAssertEqual(viewModel.lastErrorCategory, .disk)
        XCTAssertEqual(viewModel.lastErrorMessage, "History persistence failed (clear).")
    }

    func testRevealHistoryItemUsesFinalPathFallbacksToOutputFolder() {
        var opened: [URL] = []
        let historyStore = makeHistoryStore()
        let viewModel = makeViewModel(
            historyStore: historyStore,
            historyURLOpener: { opened.append($0) }
        )

        let withFinalPath = makeEntry(
            sourceURL: "https://example.com/one",
            outputFolder: "/tmp/out-folder",
            finalFilePath: "/tmp/out-folder/final.mov"
        )
        let withoutFinalPath = makeEntry(
            sourceURL: "https://example.com/two",
            outputFolder: "/tmp/fallback-folder",
            finalFilePath: nil
        )

        viewModel.revealHistoryItem(withFinalPath)
        viewModel.revealHistoryItem(withoutFinalPath)

        XCTAssertEqual(opened.count, 2)
        XCTAssertEqual(opened[0].path, "/tmp/out-folder/final.mov")
        XCTAssertEqual(opened[1].path, "/tmp/fallback-folder")
    }

    func testRedownloadHistoryItemQueuesURLAndUpdatesOutputFolder() {
        let historyStore = makeHistoryStore()
        let viewModel = makeViewModel(
            historyStore: historyStore,
            configureSettings: { model in
                model.jobStartPolicy = .manual
                model.outputFolder = "/tmp/original-folder"
            }
        )
        let entry = makeEntry(
            sourceURL: "https://www.youtube.com/watch?v=0X-b60JjHU8",
            outputFolder: "/tmp/history-folder"
        )

        viewModel.redownloadHistoryItem(entry)

        XCTAssertEqual(viewModel.settingsStore.model.outputFolder, "/tmp/history-folder")
        XCTAssertEqual(viewModel.queueReadyCount, 1)
        XCTAssertEqual(viewModel.queueItems.first?.url, "https://www.youtube.com/watch?v=0X-b60JjHU8")
    }

    func testCopyHistoryCommandWritesOnlyWhenCommandSummaryExists() {
        var copied: [String] = []
        let historyStore = makeHistoryStore()
        let viewModel = makeViewModel(
            historyStore: historyStore,
            historyClipboardWriter: { copied.append($0) }
        )

        viewModel.copyHistoryCommand(
            makeEntry(
                sourceURL: "https://example.com/a",
                outputFolder: "/tmp/out",
                commandSummary: nil
            )
        )
        viewModel.copyHistoryCommand(
            makeEntry(
                sourceURL: "https://example.com/b",
                outputFolder: "/tmp/out",
                commandSummary: ""
            )
        )
        viewModel.copyHistoryCommand(
            makeEntry(
                sourceURL: "https://example.com/c",
                outputFolder: "/tmp/out",
                commandSummary: "yt-dlp --version"
            )
        )

        XCTAssertEqual(copied, ["yt-dlp --version"])
    }

    func testAdvancedHistoryFilteringSupportsStatusSiteAndDateScope() {
        let historyStore = makeHistoryStore()
        let recent = Date()
        let weekOld = recent.addingTimeInterval(-8 * 24 * 60 * 60)
        historyStore.append(
            makeEntry(
                sourceURL: "https://youtube.com/watch?v=ok",
                outputFolder: "/tmp/a",
                lifecycleState: .completed,
                finishedAt: recent
            )
        )
        historyStore.append(
            makeEntry(
                sourceURL: "https://youtube.com/watch?v=bad",
                outputFolder: "/tmp/b",
                lifecycleState: .failed,
                finishedAt: recent
            )
        )
        historyStore.append(
            makeEntry(
                sourceURL: "https://vimeo.com/old",
                outputFolder: "/tmp/c",
                lifecycleState: .failed,
                finishedAt: weekOld
            )
        )
        let viewModel = makeViewModel(historyStore: historyStore)

        let failedYouTube = viewModel.filteredHistoryEntries(
            query: "",
            status: .failed,
            siteQuery: "youtube",
            dateScope: .all
        )
        XCTAssertEqual(failedYouTube.count, 1)
        XCTAssertEqual(failedYouTube.first?.sourceURL.contains("youtube.com"), true)

        let recentFailed = viewModel.filteredHistoryEntries(
            query: "",
            status: .failed,
            siteQuery: "",
            dateScope: .week
        )
        XCTAssertEqual(recentFailed.count, 1)
    }

    func testExportHistoryCSVWritesFile() {
        let historyStore = makeHistoryStore()
        let entry = makeEntry(
            sourceURL: "https://example.com/video",
            outputFolder: "/tmp/out",
            lifecycleState: .failed,
            errorMessage: "authorization: secret token"
        )
        historyStore.append(entry)
        let viewModel = makeViewModel(historyStore: historyStore)
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-export-\(UUID().uuidString).csv")

        let exported = viewModel.exportHistoryCSV(entries: viewModel.historyEntries, to: outputURL)
        XCTAssertTrue(exported)
        let payload = try? String(contentsOf: outputURL, encoding: .utf8)
        XCTAssertNotNil(payload)
        XCTAssertTrue(payload?.contains("source_url") == true)
        XCTAssertTrue(payload?.contains("https://example.com/video") == true)
        XCTAssertFalse(payload?.contains("secret token") == true)
    }
}
