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
        makeViewModel(
            scan: scan,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            nowProvider: Date.init
        )
    }

    private func makeViewModel(
        scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?),
        recentJobs: RecentJobsStore,
        nowProvider: @escaping () -> Date = Date.init
    ) -> AppViewModel {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        return AppViewModel(
            settingsStore: settings,
            recentJobs: recentJobs,
            toolLocator: locator,
            startupService: startup,
            nowProvider: nowProvider
        )
    }

    private func makeRunnerBackedViewModel() -> AppViewModel {
        let stub = executableURL(named: "yt-dlp-stub")
        return makeViewModel {
            (ytDlp: stub, ffmpeg: stub, aria2c: nil)
        }
    }

    private func makeRecentJobsStore(_ jobs: [DownloadJob]) -> RecentJobsStore {
        let store = RecentJobsStore(
            maxItems: 20,
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
        )
        for job in jobs {
            store.append(job)
        }
        return store
    }

    private func makeJob(
        url: String,
        mediaType: MediaType,
        quality: VideoQuality,
        outputFolder: String,
        concurrent: Int = 1,
        fragments: Int = 16,
        rateLimit: String? = nil,
        createdAt: Date = Date()
    ) -> DownloadJob {
        var job = DownloadJob(urls: [url])
        job.createdAt = createdAt
        job.mediaType = mediaType
        job.videoQuality = quality
        job.outputFolder = outputFolder
        job.concurrentDownloads = concurrent
        job.fragments = fragments
        job.rateLimit = rateLimit
        return job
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

    func testLocalRecommendationFavorsAudioOnlyWhenRecentJobsAreAudioHeavy() {
        let jobs = [
            makeJob(
                url: "https://www.youtube.com/watch?v=aaa111",
                mediaType: .audioOnly,
                quality: .best,
                outputFolder: "/tmp/audio"
            ),
            makeJob(
                url: "https://www.youtube.com/watch?v=bbb222",
                mediaType: .audioOnly,
                quality: .best,
                outputFolder: "/tmp/audio"
            ),
            makeJob(
                url: "https://www.youtube.com/watch?v=ccc333",
                mediaType: .videoWithAudio,
                quality: .max1080,
                outputFolder: "/tmp/video"
            )
        ]
        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .audioOnly)
        XCTAssertEqual(viewModel.localRecommendation?.mediaType, .audioOnly)
    }

    func testApplyLocalRecommendationUpdatesPresetAndOutputFolder() {
        let targetFolder = "/tmp/recommended-folder"
        let jobs = [
            makeJob(
                url: "https://www.youtube.com/watch?v=ddd444",
                mediaType: .videoWithAudio,
                quality: .max720,
                outputFolder: targetFolder,
                concurrent: 1,
                fragments: 4,
                rateLimit: "2M"
            ),
            makeJob(
                url: "https://www.youtube.com/watch?v=eee555",
                mediaType: .videoWithAudio,
                quality: .max720,
                outputFolder: targetFolder,
                concurrent: 1,
                fragments: 4,
                rateLimit: "2M"
            ),
            makeJob(
                url: "https://www.youtube.com/watch?v=fff666",
                mediaType: .videoWithAudio,
                quality: .max720,
                outputFolder: targetFolder,
                concurrent: 1,
                fragments: 4,
                rateLimit: "2M"
            )
        ]
        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store
        )

        viewModel.settingsStore.model.outputFolder = "/tmp/original"
        let applied = viewModel.applyLocalRecommendation()

        XCTAssertTrue(applied)
        XCTAssertEqual(viewModel.selectedPreset, .fast)
        XCTAssertEqual(viewModel.settingsStore.model.outputFolder, targetFolder)
        XCTAssertEqual(viewModel.settingsStore.model.mediaType, .videoWithAudio)
    }

    func testLocalRecommendationPrefersMatchingTimeAndDayHabit() {
        var components = DateComponents()
        components.year = 2026
        components.month = 2
        components.day = 12
        components.hour = 9
        components.minute = 0
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: components)!

        let contextualA = calendar.date(byAdding: .day, value: -7, to: now)!
        let contextualB = calendar.date(byAdding: .day, value: -14, to: now)!
        let contextualC = calendar.date(byAdding: .day, value: -21, to: now)!

        let eveningBase = calendar.date(byAdding: .hour, value: 10, to: now)!
        let eveningA = calendar.date(byAdding: .day, value: -1, to: eveningBase)!
        let eveningB = calendar.date(byAdding: .day, value: -2, to: eveningBase)!
        let eveningC = calendar.date(byAdding: .day, value: -3, to: eveningBase)!
        let eveningD = calendar.date(byAdding: .day, value: -4, to: eveningBase)!
        let eveningE = calendar.date(byAdding: .day, value: -5, to: eveningBase)!

        let jobs = [
            makeJob(url: "https://www.youtube.com/watch?v=eve1", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/video", concurrent: 3, fragments: 24, createdAt: eveningA),
            makeJob(url: "https://www.youtube.com/watch?v=eve2", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/video", concurrent: 3, fragments: 24, createdAt: eveningB),
            makeJob(url: "https://www.youtube.com/watch?v=eve3", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/video", concurrent: 3, fragments: 24, createdAt: eveningC),
            makeJob(url: "https://www.youtube.com/watch?v=eve4", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/video", concurrent: 3, fragments: 24, createdAt: eveningD),
            makeJob(url: "https://www.youtube.com/watch?v=eve5", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/video", concurrent: 3, fragments: 24, createdAt: eveningE),
            makeJob(url: "https://www.youtube.com/watch?v=ctx1", mediaType: .audioOnly, quality: .max1080, outputFolder: "/tmp/audio", createdAt: contextualA),
            makeJob(url: "https://www.youtube.com/watch?v=ctx2", mediaType: .audioOnly, quality: .max1080, outputFolder: "/tmp/audio", createdAt: contextualB),
            makeJob(url: "https://www.youtube.com/watch?v=ctx3", mediaType: .audioOnly, quality: .max1080, outputFolder: "/tmp/audio", createdAt: contextualC)
        ]

        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store,
            nowProvider: { now }
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .audioOnly)
        XCTAssertTrue(viewModel.localRecommendation?.reason.contains("weekday morning habit") == true)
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
