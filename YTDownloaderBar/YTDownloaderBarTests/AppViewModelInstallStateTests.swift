import XCTest
@testable import YT_Downloader

final class AppViewModelInstallStateTests: XCTestCase {
    private func resourceURL(named: String) -> URL {
        let testFile = URL(fileURLWithPath: #file)
        return testFile.deletingLastPathComponent()
            .appendingPathComponent("Resources")
            .appendingPathComponent(named)
    }

    private func executableURL(named: String) -> URL {
        let url = resourceURL(named: named)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func makeViewModel(scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)) -> AppViewModel {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        return AppViewModel(settingsStore: settings, toolLocator: locator, startupService: startup)
    }

    private func makeRunnerBackedViewModel() -> AppViewModel {
        let stub = executableURL(named: "yt-dlp-stub")
        return makeViewModel {
            (ytDlp: stub, ffmpeg: stub, aria2c: nil)
        }
    }

    private func waitForCondition(
        timeout: TimeInterval = 8.0,
        file: StaticString = #filePath,
        line: UInt = #line,
        _ condition: () -> Bool
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        XCTFail("Condition not met within \(timeout) seconds", file: file, line: line)
    }

    func testInstallCompletionStateReturnsIdleWhenNothingMissing() {
        XCTAssertEqual(AppViewModel.installCompletionState(missingRequiredTools: []), .idle)
    }

    func testInstallCompletionStateReturnsPartialWhenAnyMissing() {
        XCTAssertEqual(
            AppViewModel.installCompletionState(missingRequiredTools: ["yt-dlp"]),
            .partial(["yt-dlp"])
        )
    }

    func testInstallerUIStateMapsRunningToInstalling() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.installState = .running
        XCTAssertEqual(viewModel.installerUIState, .installing)
    }

    func testInstallerUIStateMapsPartialToPartial() {
        let viewModel = makeViewModel { (ytDlp: nil, ffmpeg: nil, aria2c: nil) }
        viewModel.installState = .partial(["yt-dlp", "ffmpeg"])
        XCTAssertEqual(viewModel.installerUIState, .partialRequired(["yt-dlp", "ffmpeg"]))
    }

    func testInstallerUIStateMapsFailedToFailed() {
        let viewModel = makeViewModel { (ytDlp: nil, ffmpeg: nil, aria2c: nil) }
        viewModel.installState = .failed("brew exited with 1")
        XCTAssertEqual(viewModel.installerUIState, .failed("brew exited with 1"))
    }

    func testInstallerUIStateIdleHiddenWhenToolsPresent() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: URL(fileURLWithPath: "/usr/bin/true"))
        }
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .hidden)
    }

    func testInstallerUIStateIdleMissingWhenRequiredToolsAbsent() {
        let viewModel = makeViewModel { (ytDlp: nil, ffmpeg: nil, aria2c: nil) }
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .missingRequired(["yt-dlp"]))
    }

    func testInstallerUIStateIdleAdvisoryWhenOnlyOptionalToolsAbsent() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .advisoryOptional(["aria2c"]))
    }

    func testInstallerUIStateTreatsMissingFFmpegAsOptional() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        }
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .advisoryOptional(["ffmpeg", "aria2c"]))
    }

    func testApplySmartPresetFast() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }

        viewModel.applySmartPreset(.fast)

        XCTAssertEqual(viewModel.settingsStore.model.mediaType, .videoWithAudio)
        XCTAssertEqual(viewModel.settingsStore.model.videoQuality, .max720)
        XCTAssertEqual(viewModel.settingsStore.model.performanceProfile, .batterySaver)
        XCTAssertEqual(viewModel.settingsStore.model.fragments, 4)
    }

    func testApplySmartPresetAudioOnly() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }

        viewModel.applySmartPreset(.audioOnly)

        XCTAssertEqual(viewModel.settingsStore.model.mediaType, .audioOnly)
        XCTAssertEqual(viewModel.settingsStore.model.audioFormat, .mp3)
        XCTAssertEqual(viewModel.settingsStore.model.performanceProfile, .balanced)
    }

    func testRetryAllFailedMovesFailedItemsToQueued() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }

        viewModel.queueItems = [
            QueueItem(id: UUID(), url: "https://a.example", createdAt: Date(), attemptCount: 1, state: .failed, lastErrorMessage: "boom"),
            QueueItem(id: UUID(), url: "https://b.example", createdAt: Date(), attemptCount: 1, state: .success, lastErrorMessage: nil)
        ]

        viewModel.retryAllFailed()

        XCTAssertEqual(viewModel.queueItems[0].state, .queued)
        XCTAssertNil(viewModel.queueItems[0].lastErrorMessage)
        XCTAssertEqual(viewModel.queueItems[1].state, .success)
    }

    func testQueueTreatsCaseSensitiveQueryValuesAsDistinct() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.startDownload(urls: [
            "https://www.youtube.com/watch?v=AbCdEF12",
            "https://www.youtube.com/watch?v=abcdef12"
        ])

        waitForCondition {
            viewModel.queueItems.count == 2
        }
        XCTAssertEqual(viewModel.queueItems.map(\.url), [
            "https://www.youtube.com/watch?v=AbCdEF12",
            "https://www.youtube.com/watch?v=abcdef12"
        ])
    }

    func testURLInputAnalysisMarksAdultURLsAsBlocked() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        }

        let analysis = viewModel.urlInputAnalysis(raw: """
        https://www.youtube.com/watch?v=0X-b60JjHU8
        https://www.pornhub.com/view_video.php?viewkey=abc123
        """)

        XCTAssertEqual(analysis.readyLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(analysis.blockedLinks, ["https://www.pornhub.com/view_video.php?viewkey=abc123"])
    }

    func testRemoveQueueItemDropsItFromList() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        let idA = UUID()
        let idB = UUID()
        viewModel.queueItems = [
            QueueItem(id: idA, url: "https://a.example", createdAt: Date(), attemptCount: 0, state: .queued, lastErrorMessage: nil),
            QueueItem(id: idB, url: "https://b.example", createdAt: Date(), attemptCount: 0, state: .queued, lastErrorMessage: nil)
        ]

        viewModel.removeQueueItem(idA)

        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.id, idB)
    }

    func testFormatUnavailableErrorActionSetsSaferDefaults() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.settingsStore.model.videoQuality = .best
        viewModel.settingsStore.model.compatibility = .forceH264Recode

        viewModel.performErrorAction(for: .formatUnavailable)

        XCTAssertEqual(viewModel.settingsStore.model.videoQuality, .max720)
        XCTAssertEqual(viewModel.settingsStore.model.compatibility, .default)
    }

    func testCancelStopsQueueAfterCurrentItem() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1",
            "https://www.youtube.com/watch?v=o62D7cX3hs4"
        ])

        waitForCondition {
            viewModel.queueItems.count == 2 && viewModel.queueItems[0].state == .running
        }

        viewModel.cancel()

        waitForCondition {
            viewModel.queueItems.count == 2 &&
            viewModel.queueItems[0].state == .canceled &&
            viewModel.runner.state == .canceled
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertEqual(viewModel.queueItems[1].state, .queued)
        XCTAssertFalse(viewModel.isQueueRunning)
    }

    func testCancelDoesNotSetFailureErrorState() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"
        ])

        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.cancel()

        waitForCondition {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .canceled &&
            viewModel.runner.state == .canceled
        }

        XCTAssertNil(viewModel.queueItems[0].lastErrorMessage)
        XCTAssertNil(viewModel.lastErrorMessage)
        XCTAssertNil(viewModel.lastErrorCategory)
    }
}
