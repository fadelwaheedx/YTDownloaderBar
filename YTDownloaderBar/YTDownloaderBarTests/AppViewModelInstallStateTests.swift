import XCTest
import SQLite3
@testable import YT_Downloader

private final class FakeEngineUpdater: EngineUpdating {
    var checkResultByChannel: [EngineChannel: EngineCheckResult] = [:]
    var checkErrorByChannel: [EngineChannel: Error] = [:]
    var applyError: Error?
    private(set) var checkedChannels: [EngineChannel] = []
    private(set) var appliedUpdates: [(descriptor: EngineReleaseDescriptor, channel: EngineChannel)] = []

    func checkLatestRelease(channel: EngineChannel, etag: String?) async throws -> EngineCheckResult {
        checkedChannels.append(channel)
        if let error = checkErrorByChannel[channel] {
            throw error
        }
        return checkResultByChannel[channel] ?? .upToDate(etag: etag)
    }

    func applyUpdate(_ descriptor: EngineReleaseDescriptor, channel: EngineChannel) async throws -> EngineInstallResult {
        appliedUpdates.append((descriptor: descriptor, channel: channel))
        if let applyError {
            throw applyError
        }
        return EngineInstallResult(binaryURL: URL(fileURLWithPath: "/tmp/yt-dlp"), previousBinaryURL: nil)
    }
}

@MainActor
final class AppViewModelInstallStateTests: XCTestCase {
    private func executableURL(named: String) -> URL {
        TestExecutableFixture.make(named: named)
    }

    private func makeViewModel(scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)) -> AppViewModel {
        makeViewModel(
            scan: scan,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: nil,
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false,
            nowProvider: Date.init
        )
    }

    private func makeViewModel(
        scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?),
        recentJobs: RecentJobsStore,
        configureSettings: ((inout SettingsModel) -> Void)? = nil,
        engineUpdateService: EngineUpdating? = nil,
        enableAutomaticEngineChecks: Bool = false,
        jobStore: DownloadJobStore? = nil,
        historyStore: DownloadHistoryStore? = nil,
        nowProvider: @escaping () -> Date = Date.init
    ) -> AppViewModel {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        if let configureSettings {
            var model = settings.model
            configureSettings(&model)
            settings.model = model
        }
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        let resolvedHistoryStore = historyStore ?? DownloadHistoryStore(
            maxItems: 200,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("history-tests-\(UUID().uuidString)")
                .appendingPathExtension("json")
        )
        return AppViewModel(
            settingsStore: settings,
            recentJobs: recentJobs,
            toolLocator: locator,
            startupService: startup,
            engineUpdateService: engineUpdateService,
            historyStore: resolvedHistoryStore,
            enableAutomaticEngineChecks: enableAutomaticEngineChecks,
            jobStore: jobStore ?? makeIsolatedJobStore(),
            nowProvider: nowProvider
        )
    }

    private func makeViewModel(
        toolLocator: ToolLocator,
        recentJobs: RecentJobsStore,
        configureSettings: ((inout SettingsModel) -> Void)? = nil,
        engineUpdateService: EngineUpdating? = nil,
        enableAutomaticEngineChecks: Bool = false,
        jobStore: DownloadJobStore? = nil,
        historyStore: DownloadHistoryStore? = nil,
        nowProvider: @escaping () -> Date = Date.init
    ) -> AppViewModel {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        if let configureSettings {
            var model = settings.model
            configureSettings(&model)
            settings.model = model
        }
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        let resolvedHistoryStore = historyStore ?? DownloadHistoryStore(
            maxItems: 200,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("history-tests-\(UUID().uuidString)")
                .appendingPathExtension("json")
        )
        return AppViewModel(
            settingsStore: settings,
            recentJobs: recentJobs,
            toolLocator: toolLocator,
            startupService: startup,
            engineUpdateService: engineUpdateService,
            historyStore: resolvedHistoryStore,
            enableAutomaticEngineChecks: enableAutomaticEngineChecks,
            jobStore: jobStore ?? makeIsolatedJobStore(),
            nowProvider: nowProvider
        )
    }

    private func makeIsolatedJobStoreWithURL(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> (store: DownloadJobStore, url: URL) {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-store-\(UUID().uuidString).sqlite3")
        do {
            return (try DownloadJobStore(databaseURL: dbURL), dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            let fallbackURL = FileManager.default.temporaryDirectory
                .appendingPathComponent("queue-store-fallback-\(UUID().uuidString).sqlite3")
            return (try! DownloadJobStore(databaseURL: fallbackURL), fallbackURL)
        }
    }

    private func eventExists(databaseURL: URL, jobID: UUID, eventType: String) -> Bool {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            return false
        }
        defer { sqlite3_close(db) }

        var stmt: OpaquePointer?
        let sql = "SELECT COUNT(1) FROM job_events WHERE job_id = ? AND event_type = ?;"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else {
            return false
        }
        defer { sqlite3_finalize(stmt) }

        sqlite3_bind_text(stmt, 1, jobID.uuidString, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        sqlite3_bind_text(stmt, 2, eventType, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))

        guard sqlite3_step(stmt) == SQLITE_ROW else { return false }
        return sqlite3_column_int(stmt, 0) > 0
    }

    private func makeIsolatedJobStore(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-store-\(UUID().uuidString).sqlite3")
        do {
            return try DownloadJobStore(databaseURL: dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            return try! DownloadJobStore(
                databaseURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("queue-store-fallback-\(UUID().uuidString).sqlite3")
            )
        }
    }

    private func appSupportLogsDirectory() -> URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
    }

    private func makeRunnerBackedViewModel() -> AppViewModel {
        let stub = executableURL(named: "yt-dlp-stub")
        return makeViewModel {
            (ytDlp: stub, ffmpeg: stub, aria2c: nil)
        }
    }

    private func makeViewModelWithOnlyOptionalMissing() -> AppViewModel {
        makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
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
        XCTAssertEqual(viewModel.installerUIState, .missingRequired(["yt-dlp", "ffmpeg"]))
        XCTAssertTrue(viewModel.installerBlocksPrimaryWorkflow)
    }

    func testInstallerUIStateIdleAdvisoryWhenOnlyOptionalToolsAbsent() {
        let viewModel = makeViewModelWithOnlyOptionalMissing()
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .advisoryOptional(["aria2c"]))
    }

    func testAdvisoryOptionalStateUsesOptionalActionSet() {
        let viewModel = makeViewModelWithOnlyOptionalMissing()
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .advisoryOptional(["aria2c"]))
        XCTAssertFalse(viewModel.installerBlocksPrimaryWorkflow)
    }

    func testInstallerStateReadsReuseCachedToolScan() {
        var scanCount = 0
        let viewModel = makeViewModel {
            scanCount += 1
            return (
                ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                aria2c: nil
            )
        }

        viewModel.installState = .idle
        _ = viewModel.installerUIState
        _ = viewModel.installerActionSet
        _ = viewModel.installerBlocksPrimaryWorkflow

        XCTAssertEqual(scanCount, 1)
    }

    func testInstallerUIStateTreatsMissingFFmpegAsRequired() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        }
        viewModel.installState = .idle
        XCTAssertEqual(viewModel.installerUIState, .missingRequired(["ffmpeg"]))
        XCTAssertTrue(viewModel.installerBlocksPrimaryWorkflow)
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

    func testJobFactoryBalancedProfileUsesNormalAdaptiveDefaults() {
        var settings = SettingsModel.default()
        settings.performanceProfile = .balanced
        settings.concurrentDownloads = 2

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 8)
        XCTAssertEqual(job.aria2cConnections, 8)
        XCTAssertEqual(job.concurrentDownloads, 2)
    }

    func testJobFactoryHighThroughputProfileUsesFastLANDefaults() {
        var settings = SettingsModel.default()
        settings.performanceProfile = .highThroughput
        settings.concurrentDownloads = 3

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 16)
        XCTAssertEqual(job.aria2cConnections, 16)
        XCTAssertEqual(job.concurrentDownloads, 3)
    }

    func testJobFactoryCustomProfileUsesExplicitClassicManagerOverrides() {
        var settings = SettingsModel.default()
        settings.performanceProfile = .custom
        settings.connectionsCount = 6
        settings.bandwidthLimitKBps = 900
        settings.concurrentDownloads = 4

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 6)
        XCTAssertEqual(job.aria2cConnections, 6)
        XCTAssertEqual(job.rateLimit, "900K")
        XCTAssertEqual(job.concurrentDownloads, 4)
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

    func testLocalRecommendationUsesNightBucketAtBoundaryBeforeFiveAM() {
        let calendar = Calendar.current
        var components = DateComponents()
        components.year = 2026
        components.month = 2
        components.day = 12
        components.hour = 4
        components.minute = 59
        let now = calendar.date(from: components)!

        let nightA = calendar.date(byAdding: .day, value: -7, to: now)!
        let nightB = calendar.date(byAdding: .day, value: -14, to: now)!
        let nightC = calendar.date(byAdding: .day, value: -21, to: now)!

        let morningBase = calendar.date(bySettingHour: 7, minute: 30, second: 0, of: now)!
        let morningA = calendar.date(byAdding: .day, value: -1, to: morningBase)!
        let morningB = calendar.date(byAdding: .day, value: -2, to: morningBase)!
        let morningC = calendar.date(byAdding: .day, value: -3, to: morningBase)!
        let morningD = calendar.date(byAdding: .day, value: -4, to: morningBase)!

        let jobs = [
            makeJob(url: "https://www.youtube.com/watch?v=night1", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightA),
            makeJob(url: "https://www.youtube.com/watch?v=night2", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightB),
            makeJob(url: "https://www.youtube.com/watch?v=night3", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightC),
            makeJob(url: "https://www.youtube.com/watch?v=morning1", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningA),
            makeJob(url: "https://www.youtube.com/watch?v=morning2", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningB),
            makeJob(url: "https://www.youtube.com/watch?v=morning3", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningC),
            makeJob(url: "https://www.youtube.com/watch?v=morning4", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningD)
        ]
        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store,
            nowProvider: { now }
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .audioOnly)
        XCTAssertTrue(viewModel.localRecommendation?.reason.contains("weekday night habit") == true)
    }

    func testLocalRecommendationUsesMorningBucketAtBoundaryFromFiveAM() {
        let calendar = Calendar.current
        var components = DateComponents()
        components.year = 2026
        components.month = 2
        components.day = 12
        components.hour = 5
        components.minute = 0
        let now = calendar.date(from: components)!

        let nightBase = calendar.date(bySettingHour: 4, minute: 30, second: 0, of: now)!
        let nightA = calendar.date(byAdding: .day, value: -1, to: nightBase)!
        let nightB = calendar.date(byAdding: .day, value: -2, to: nightBase)!
        let nightC = calendar.date(byAdding: .day, value: -3, to: nightBase)!

        let morningBase = calendar.date(bySettingHour: 7, minute: 15, second: 0, of: now)!
        let morningA = calendar.date(byAdding: .day, value: -7, to: morningBase)!
        let morningB = calendar.date(byAdding: .day, value: -14, to: morningBase)!
        let morningC = calendar.date(byAdding: .day, value: -21, to: morningBase)!

        let jobs = [
            makeJob(url: "https://www.youtube.com/watch?v=nighta", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightA),
            makeJob(url: "https://www.youtube.com/watch?v=nightb", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightB),
            makeJob(url: "https://www.youtube.com/watch?v=nightc", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/night", createdAt: nightC),
            makeJob(url: "https://www.youtube.com/watch?v=morninga", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningA),
            makeJob(url: "https://www.youtube.com/watch?v=morningb", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningB),
            makeJob(url: "https://www.youtube.com/watch?v=morningc", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/morning", concurrent: 1, fragments: 4, rateLimit: "2M", createdAt: morningC)
        ]
        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store,
            nowProvider: { now }
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .fast)
        XCTAssertTrue(viewModel.localRecommendation?.reason.contains("weekday morning habit") == true)
    }

    func testLocalRecommendationPrefersWeekendContextOverWeekdayHistory() {
        let calendar = Calendar.current
        var components = DateComponents()
        components.year = 2026
        components.month = 2
        components.day = 14
        components.hour = 9
        components.minute = 0
        let now = calendar.date(from: components)! // Saturday

        let weekendA = calendar.date(byAdding: .day, value: -7, to: now)!
        let weekendB = calendar.date(byAdding: .day, value: -14, to: now)!
        let weekendC = calendar.date(byAdding: .day, value: -21, to: now)!

        let weekdayBase = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: calendar.date(byAdding: .day, value: -2, to: now)!)!
        let weekdayA = calendar.date(byAdding: .day, value: -7, to: weekdayBase)!
        let weekdayB = calendar.date(byAdding: .day, value: -14, to: weekdayBase)!
        let weekdayC = calendar.date(byAdding: .day, value: -21, to: weekdayBase)!
        let weekdayD = calendar.date(byAdding: .day, value: -28, to: weekdayBase)!

        let jobs = [
            makeJob(url: "https://www.youtube.com/watch?v=weekend1", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/weekend", createdAt: weekendA),
            makeJob(url: "https://www.youtube.com/watch?v=weekend2", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/weekend", createdAt: weekendB),
            makeJob(url: "https://www.youtube.com/watch?v=weekend3", mediaType: .audioOnly, quality: .best, outputFolder: "/tmp/weekend", createdAt: weekendC),
            makeJob(url: "https://www.youtube.com/watch?v=weekday1", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/weekday", concurrent: 3, fragments: 24, createdAt: weekdayA),
            makeJob(url: "https://www.youtube.com/watch?v=weekday2", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/weekday", concurrent: 3, fragments: 24, createdAt: weekdayB),
            makeJob(url: "https://www.youtube.com/watch?v=weekday3", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/weekday", concurrent: 3, fragments: 24, createdAt: weekdayC),
            makeJob(url: "https://www.youtube.com/watch?v=weekday4", mediaType: .videoWithAudio, quality: .best, outputFolder: "/tmp/weekday", concurrent: 3, fragments: 24, createdAt: weekdayD)
        ]

        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store,
            nowProvider: { now }
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .audioOnly)
        XCTAssertTrue(viewModel.localRecommendation?.reason.contains("weekend morning habit") == true)
    }

    func testLocalRecommendationPresetTieBreakPrefersBalanced() {
        let now = Date()
        let jobs = [
            makeJob(url: "https://www.youtube.com/watch?v=tie1", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/tie", fragments: 16, createdAt: now.addingTimeInterval(-60)),
            makeJob(url: "https://www.youtube.com/watch?v=tie2", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/tie", fragments: 16, createdAt: now.addingTimeInterval(-120)),
            makeJob(url: "https://www.youtube.com/watch?v=tie3", mediaType: .videoWithAudio, quality: .max720, outputFolder: "/tmp/tie", fragments: 16, createdAt: now.addingTimeInterval(-180))
        ]

        let store = makeRecentJobsStore(jobs)
        let viewModel = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: store
        )

        XCTAssertEqual(viewModel.localRecommendation?.preset, .balanced)
    }

    func testRetryAllFailedMovesFailedItemsToQueued() {
        let viewModel = makeViewModel {
            (ytDlp: nil, ffmpeg: nil, aria2c: nil)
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

    func testOutputFolderCreationFailureMarksQueueItemFailedImmediately() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.settingsStore.model.outputFolder = "/dev/null/YTDownloaderBarTests"

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems[0].state, .failed)
        XCTAssertTrue(viewModel.queueItems[0].lastErrorMessage?.contains("Failed to create output folder") == true)
        XCTAssertEqual(viewModel.lastErrorCategory, .disk)
        XCTAssertEqual(viewModel.queuedPayloadCount, 0)
    }

    func testDiskFullRunnerFailureCategorizedAsDiskAndQueueStateRemainsConsistent() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=diskfull&stub=disk-full"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .failed
        }

        XCTAssertEqual(viewModel.lastErrorCategory, .disk)
        XCTAssertFalse((viewModel.lastErrorMessage ?? "").isEmpty)
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems[0].state, .failed)
    }

    func testPermissionDeniedRunnerFailureCategorizedAsDiskAndQueueStateRemainsConsistent() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=permdenied&stub=permission-denied"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .failed
        }

        XCTAssertEqual(viewModel.lastErrorCategory, .disk)
        XCTAssertFalse((viewModel.lastErrorMessage ?? "").isEmpty)
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems[0].state, .failed)
    }

    func testFailedQueueItemCleansUpTemporaryArtifacts() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        let failedItemID = UUID()

        let tempDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("tmp", isDirectory: true)
            .appendingPathComponent(failedItemID.uuidString, isDirectory: true)

        try? FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: tempDirectory.path))

        viewModel.cleanupTemporaryArtifactsForTesting(jobID: failedItemID)

        XCTAssertFalse(FileManager.default.fileExists(atPath: tempDirectory.path))
    }

    func testCompletedQueueItemPrunesQueuedPayload() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        waitForCondition {
            guard let state = viewModel.queueItems.first?.state else { return false }
            return state == .success || state == .failed || state == .canceled
        }
        switch viewModel.queueItems.first?.state {
        case .success:
            XCTAssertEqual(viewModel.queuedPayloadCount, 0)
        case .failed, .canceled:
            XCTAssertEqual(viewModel.queuedPayloadCount, 1)
        default:
            XCTFail("Queue item did not reach a terminal state")
        }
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

    func testMenuBarGlanceNeedsAttentionForFailedQueueItemsAndRecoveryRetries() {
        let viewModel = makeViewModel {
            (ytDlp: nil, ffmpeg: nil, aria2c: nil)
        }
        viewModel.queueItems = [
            QueueItem(id: UUID(), url: "https://a.example", createdAt: Date(), attemptCount: 1, state: .failed, lastErrorMessage: "boom"),
            QueueItem(id: UUID(), url: "https://b.example", createdAt: Date(), attemptCount: 1, state: .failed, lastErrorMessage: "boom2")
        ]

        XCTAssertEqual(viewModel.menuBarGlanceState.phase, .needsAttention)
        XCTAssertEqual(viewModel.menuBarGlanceState.detailText, "Needs Attention: 2 items failed")
        XCTAssertEqual(viewModel.menuBarGlanceState.recoveryTitle, "Retry Failed")

        let handled = viewModel.performMenuBarRecoveryAction()

        XCTAssertTrue(handled)
        XCTAssertTrue(viewModel.queueItems.allSatisfy { $0.state == .queued })
    }

    func testMenuBarGlanceNeedsAttentionForErrorCategoryAndRecoveryAppliesAction() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.lastErrorCategory = .extractor
        viewModel.lastErrorMessage = "Extractor error"

        XCTAssertEqual(viewModel.menuBarGlanceState.phase, .needsAttention)
        XCTAssertEqual(viewModel.menuBarGlanceState.detailText, "Needs Attention: Extractor issue")
        XCTAssertEqual(viewModel.menuBarGlanceState.recoveryTitle, "Update engine now")

        let handled = viewModel.performMenuBarRecoveryAction()

        XCTAssertTrue(handled)
    }

    func testMenuBarGlanceErrorCategoryTakesPriorityOverFailedCount() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.queueItems = [
            QueueItem(id: UUID(), url: "https://a.example", createdAt: Date(), attemptCount: 1, state: .failed, lastErrorMessage: "boom")
        ]
        viewModel.lastErrorCategory = .network
        viewModel.lastErrorMessage = "Timeout"

        XCTAssertEqual(viewModel.menuBarGlanceState.phase, .needsAttention)
        XCTAssertEqual(viewModel.menuBarGlanceState.detailText, "Needs Attention: Network issue")
        XCTAssertEqual(viewModel.menuBarGlanceState.recoveryTitle, "Retry with fewer connections")
    }

    func testMenuBarRecoveryAppliesErrorActionBeforeRetryWhenBothExist() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.queueItems = [
            QueueItem(id: UUID(), url: "https://a.example", createdAt: Date(), attemptCount: 1, state: .failed, lastErrorMessage: "boom")
        ]
        viewModel.lastErrorCategory = .network
        viewModel.lastErrorMessage = "Timeout"
        viewModel.settingsStore.model.concurrentDownloads = 6
        viewModel.settingsStore.model.fragments = 24
        viewModel.settingsStore.model.aria2cConnections = 12

        let handled = viewModel.performMenuBarRecoveryAction()

        XCTAssertTrue(handled)
        XCTAssertEqual(viewModel.settingsStore.model.concurrentDownloads, 1)
        XCTAssertEqual(viewModel.settingsStore.model.fragments, 8)
        XCTAssertEqual(viewModel.settingsStore.model.aria2cConnections, 4)
        XCTAssertEqual(viewModel.queueItems.first?.state, .failed)
    }

    func testNetworkErrorActionReducesParallelism() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.settingsStore.model.concurrentDownloads = 6
        viewModel.settingsStore.model.fragments = 24
        viewModel.settingsStore.model.aria2cConnections = 12

        viewModel.performErrorAction(for: .network)

        XCTAssertEqual(viewModel.settingsStore.model.concurrentDownloads, 1)
        XCTAssertEqual(viewModel.settingsStore.model.fragments, 8)
        XCTAssertEqual(viewModel.settingsStore.model.aria2cConnections, 4)
    }

    func testAuthErrorActionTitleMatchesHelpAction() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }

        XCTAssertEqual(viewModel.errorActionTitle(.auth), "Open cookie help")
    }

    func testManualEnginePolicySkipsAutomaticChecksOnChannelChanges() {
        let updater = FakeEngineUpdater()
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(updater.checkedChannels.isEmpty)

        viewModel.settingsStore.model.engineChannel = .nightly
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(updater.checkedChannels.isEmpty)
    }

    func testAutoEnginePolicyChecksOnLaunchAndWhenChannelChanges() {
        let updater = FakeEngineUpdater()
        updater.checkResultByChannel = [
            .stable: .upToDate(etag: "\"stable\""),
            .nightly: .upToDate(etag: "\"nightly\"")
        ]

        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .autoCheckPromptApply
                model.engineChannel = .stable
            },
            engineUpdateService: updater,
            enableAutomaticEngineChecks: true
        )

        waitForCondition {
            updater.checkedChannels.contains(.stable)
        }
        let checksBeforeSwitch = updater.checkedChannels.count

        viewModel.settingsStore.model.engineChannel = .nightly

        waitForCondition {
            updater.checkedChannels.contains(.nightly)
        }
        XCTAssertGreaterThan(updater.checkedChannels.count, checksBeforeSwitch)
    }

    func testChangingEngineChannelClearsPendingUpdateAndBlocksApplyUntilRecheck() {
        let updater = FakeEngineUpdater()
        let stableRelease = EngineReleaseDescriptor(
            version: "2026.02.14",
            downloadURL: URL(string: "https://example.com/yt-dlp-stable")!,
            etag: "\"etag-stable\""
        )
        updater.checkResultByChannel[.stable] = .updateAvailable(stableRelease)

        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        viewModel.triggerEngineUpdateCheck()
        waitForCondition {
            viewModel.engineUpdateStatus.contains("Engine update available")
        }

        viewModel.settingsStore.model.engineChannel = .nightly
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(viewModel.engineUpdateStatus, "Not checked")

        viewModel.triggerEngineUpdateApply()
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(updater.appliedUpdates.isEmpty)
        XCTAssertEqual(viewModel.engineUpdateStatus, "No pending engine update")
    }

    func testEngineUpdateCheckQueuesUntilIdleWhenDownloadIsActive() {
        let updater = FakeEngineUpdater()
        updater.checkResultByChannel[.stable] = .upToDate(etag: nil)
        let stub = executableURL(named: "yt-dlp-stub")
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: stub, ffmpeg: stub, aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"])
        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.triggerEngineUpdateCheck()

        XCTAssertEqual(viewModel.engineUpdateStatus, "Engine update check queued until queue is idle")
        XCTAssertTrue(updater.checkedChannels.isEmpty)

        viewModel.cancel()
        waitForCondition {
            updater.checkedChannels.contains(.stable)
        }
    }

    func testEngineUpdateApplyQueuesUntilIdleWhenDownloadIsActive() {
        let updater = FakeEngineUpdater()
        let stableRelease = EngineReleaseDescriptor(
            version: "2026.02.14",
            downloadURL: URL(string: "https://example.com/yt-dlp-stable")!,
            etag: "\"etag-stable\""
        )
        updater.checkResultByChannel[.stable] = .updateAvailable(stableRelease)
        let stub = executableURL(named: "yt-dlp-stub")
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: stub, ffmpeg: stub, aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        viewModel.triggerEngineUpdateCheck()
        waitForCondition {
            viewModel.engineUpdateStatus.contains("Engine update available")
        }

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"])
        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.triggerEngineUpdateApply()

        XCTAssertEqual(viewModel.engineUpdateStatus, "Engine update install queued until queue is idle")
        XCTAssertTrue(updater.appliedUpdates.isEmpty)

        viewModel.cancel()
        waitForCondition {
            updater.appliedUpdates.count == 1
        }
    }

    func testEngineUpdateCheckHandlesManifestUnconfiguredChannel() {
        let updater = FakeEngineUpdater()
        updater.checkErrorByChannel[.stable] = EngineUpdateError.manifestUnconfigured(channel: .stable)
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        viewModel.triggerEngineUpdateCheck()
        waitForCondition {
            viewModel.engineUpdateStatus == "Engine updates are not configured for stable in this build."
        }
        XCTAssertFalse(viewModel.engineUpdateConfigured)
    }

    func testEngineUpdateApplyHandlesManifestUnconfiguredChannel() {
        let updater = FakeEngineUpdater()
        let stableRelease = EngineReleaseDescriptor(
            version: "2026.02.14",
            downloadURL: URL(string: "https://example.com/yt-dlp-stable")!,
            etag: "\"etag-stable\""
        )
        updater.checkResultByChannel[.stable] = .updateAvailable(stableRelease)
        updater.applyError = EngineUpdateError.manifestUnconfigured(channel: .stable)
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            },
            engineUpdateService: updater
        )

        viewModel.triggerEngineUpdateCheck()
        waitForCondition {
            viewModel.engineUpdateStatus.contains("Engine update available")
        }

        viewModel.triggerEngineUpdateApply()
        waitForCondition {
            viewModel.engineUpdateStatus == "Engine updates are not configured for stable in this build."
        }
        XCTAssertFalse(viewModel.engineUpdateConfigured)
    }

    func testDependencyUpdateQueuesUntilIdleWhenDownloadIsActive() {
        let stub = executableURL(named: "yt-dlp-stub")
        let locator = ToolLocator(
            scanOverride: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/usr/bin/true") },
            whichOverride: { name in
                if name == "npm" {
                    return URL(fileURLWithPath: "/usr/bin/true")
                }
                return nil
            },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let viewModel = makeViewModel(
            toolLocator: locator,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: nil,
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"])
        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.updateDependencies(mode: .missingOnly)

        XCTAssertEqual(viewModel.installLastLine, "Dependency update queued until queue is idle")
        XCTAssertEqual(viewModel.installState, .idle)

        viewModel.cancel()
        waitForCondition {
            viewModel.installDiagnostics.contains { $0.message.contains("Running dependency update:") }
        }
    }

    func testRunUpdateAllQueuesUntilIdleWhenDownloadIsActive() {
        let updater = FakeEngineUpdater()
        updater.checkResultByChannel[.stable] = .upToDate(etag: nil)
        let stub = executableURL(named: "yt-dlp-stub")
        let locator = ToolLocator(
            scanOverride: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/usr/bin/true") },
            whichOverride: { name in
                if name == "npm" {
                    return URL(fileURLWithPath: "/usr/bin/true")
                }
                return nil
            },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let viewModel = makeViewModel(
            toolLocator: locator,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: nil,
            engineUpdateService: updater,
            enableAutomaticEngineChecks: false
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"])
        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.runUpdateAll()
        XCTAssertEqual(viewModel.updateAllStatus, "Update all queued until queue is idle")
        XCTAssertFalse(viewModel.updateAllInFlight)

        viewModel.cancel()
        waitForCondition {
            viewModel.updateAllStatus.contains("Update all completed")
        }
        XCTAssertTrue(viewModel.updateAllLastSummary.contains("Dependencies:"))
    }

    func testRunUpdateAllPublishesSummaryAfterCompletion() {
        let updater = FakeEngineUpdater()
        updater.checkResultByChannel[.stable] = .upToDate(etag: nil)
        let stub = executableURL(named: "yt-dlp-stub")
        let locator = ToolLocator(
            scanOverride: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/usr/bin/true") },
            whichOverride: { name in
                if name == "npm" {
                    return URL(fileURLWithPath: "/usr/bin/true")
                }
                return nil
            },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let viewModel = makeViewModel(
            toolLocator: locator,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: nil,
            engineUpdateService: updater,
            enableAutomaticEngineChecks: false
        )

        viewModel.runUpdateAll()
        waitForCondition {
            !viewModel.updateAllInFlight && !viewModel.updateAllLastSummary.isEmpty
        }

        XCTAssertTrue(viewModel.updateAllStatus.contains("Update all completed"))
        XCTAssertTrue(viewModel.updateAllLastSummary.contains("App:"))
        XCTAssertTrue(viewModel.updateAllLastSummary.contains("Dependencies:"))
    }

    func testDependencyInstallQueuesUntilIdleWhenDownloadIsActive() {
        let stub = executableURL(named: "yt-dlp-stub")
        let locator = ToolLocator(
            scanOverride: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/usr/bin/true") },
            whichOverride: { name in
                if name == "npm" {
                    return URL(fileURLWithPath: "/usr/bin/true")
                }
                return nil
            },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let viewModel = makeViewModel(
            toolLocator: locator,
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: nil,
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"])
        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.installDependencies(mode: .missingOnly)

        XCTAssertEqual(viewModel.installLastLine, "Dependency install queued until queue is idle")
        XCTAssertEqual(viewModel.installState, .idle)

        viewModel.cancel()
        waitForCondition {
            viewModel.installDiagnostics.contains { $0.message.contains("Running install:") }
        }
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

    func testRetryCanceledItemRunsAgainAndCompletes() {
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

        guard let id = viewModel.queueItems.first?.id else {
            XCTFail("Expected canceled queue item")
            return
        }

        viewModel.retryQueueItem(id)

        waitForCondition {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .success
        }
        XCTAssertNotEqual(viewModel.queueItems[0].lastErrorMessage, "Job payload missing.")
    }

    func testHistoryEntryRecordedAfterSuccessfulRun() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        waitForCondition {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .success
        }

        XCTAssertEqual(viewModel.historyEntries.count, 1)
        guard let entry = viewModel.historyEntries.first else {
            XCTFail("Expected history entry")
            return
        }
        XCTAssertEqual(entry.sourceURL, "https://www.youtube.com/watch?v=0X-b60JjHU8")
        XCTAssertEqual(entry.lifecycleState, .completed)
        XCTAssertNil(entry.errorMessage)
        XCTAssertTrue((entry.commandSummary ?? "").contains("yt-dlp"))
    }

    func testHistoryEntryRecordedAfterFailedRun() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation
        viewModel.settingsStore.model.safetyMode = .off

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=force-fail&stub=force-fail"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .failed
        }

        XCTAssertEqual(viewModel.historyEntries.count, 1)
        guard let entry = viewModel.historyEntries.first else {
            XCTFail("Expected history entry")
            return
        }
        XCTAssertEqual(entry.lifecycleState, .failed)
        XCTAssertNotNil(entry.errorMessage)
    }

    func testThrottlingFailureRetriesOnceWithReducedConnections() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.performanceProfile = .highThroughput
        viewModel.settingsStore.model.concurrentDownloads = 3
        viewModel.settingsStore.model.fragments = 16
        viewModel.settingsStore.model.connectionsCount = 16

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=throttle-fail&stub=throttle-fail"])

        waitForCondition {
            viewModel.queueItems.count == 1 &&
            viewModel.queueItems[0].state == .failed
        }

        guard let item = viewModel.queueItems.first else {
            XCTFail("Expected queue item")
            return
        }

        XCTAssertEqual(item.attemptCount, 2)
        XCTAssertEqual(viewModel.lastErrorCategory, .network)
        XCTAssertEqual(viewModel.historyEntries.count, 1)
        XCTAssertEqual(viewModel.historyEntries.first?.lifecycleState, .failed)
        XCTAssertEqual(viewModel.downloadDetails(for: item.id)?.connectionsCount, 8)
    }

    func testDownloadDetailsTitleTracksRunningAndPausedStates() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])

        waitForCondition {
            viewModel.queueItems.count == 1 &&
            (viewModel.queueItems[0].state == .running || viewModel.queueItems[0].state == .success)
        }

        guard let item = viewModel.queueItems.first else {
            XCTFail("Expected queue item")
            return
        }

        if item.state == .running {
            let runningTitle = viewModel.downloadDetails(for: item.id)?.title ?? ""
            XCTAssertTrue(runningTitle.contains("%"))

            viewModel.pauseQueueItem(item.id)
            waitForCondition {
                viewModel.queueItems.first?.state == .paused
            }

            let pausedTitle = viewModel.downloadDetails(for: item.id)?.title ?? ""
            XCTAssertTrue(pausedTitle.hasPrefix("Paused - "))
        } else {
            let completedTitle = viewModel.downloadDetails(for: item.id)?.title ?? ""
            XCTAssertFalse(completedTitle.hasPrefix("Paused - "))
        }
    }

    func testApplyDetailsConnectionsAndOptionsClampAndPersist() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .manual

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        guard let item = viewModel.queueItems.first else {
            XCTFail("Expected queue item")
            return
        }

        viewModel.applyDetailsConnections(jobID: item.id, connectionsCount: 99, rememberOnResume: true)
        viewModel.applyDetailsOptions(jobID: item.id, bandwidthLimitKBps: -12, rememberOnResume: true, showCompletionDialog: false)

        guard let details = viewModel.downloadDetails(for: item.id) else {
            XCTFail("Expected details view model")
            return
        }

        XCTAssertEqual(details.connectionsCount, 32)
        XCTAssertEqual(details.segments.count, 32)
        XCTAssertEqual(details.bandwidthLimitKBps, 0)
        XCTAssertTrue(details.rememberOnResume)
        XCTAssertFalse(viewModel.settingsStore.model.showCompletionDialog)
    }

    func testQueuedJobUsesCurrentOutputSettingsAndConflictPolicy() throws {
        let isolated = makeIsolatedJobStoreWithURL()
        let outputFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("sc01-output-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .manual
                model.outputFolder = outputFolder.path
                model.outputTemplate = "%(title)s [%(id)s].%(ext)s"
                model.outputConflictPolicy = .overwrite
            },
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false,
            jobStore: isolated.store
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .queued)

        let pending = try isolated.store.fetchPendingJobs()
        guard let saved = pending.first?.job else {
            XCTFail("Expected queued job payload")
            return
        }

        XCTAssertEqual(saved.outputFolder, outputFolder.path)
        XCTAssertEqual(saved.outputTemplate, "%(title)s [%(id)s].%(ext)s")
        XCTAssertEqual(saved.outputConflictPolicy, .overwrite)
    }

    func testQueuedJobIncludesProxySettingsFromModelAndRedactsPasswordAtRest() throws {
        let isolated = makeIsolatedJobStoreWithURL()
        let outputFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("sc06-output-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .manual
                model.outputFolder = outputFolder.path
                model.proxyType = .socks5
                model.proxyAddress = "127.0.0.1"
                model.proxyPort = 1080
                model.proxyUser = "alice"
                model.proxyPassword = "top-secret"
            },
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false,
            jobStore: isolated.store
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .queued)

        let pending = try isolated.store.fetchPendingJobs()
        guard let saved = pending.first?.job else {
            XCTFail("Expected queued job payload")
            return
        }

        XCTAssertEqual(saved.proxyType, .socks5)
        XCTAssertEqual(saved.proxyAddress, "127.0.0.1")
        XCTAssertEqual(saved.proxyPort, 1080)
        XCTAssertEqual(saved.proxyUser, "alice")
        XCTAssertEqual(saved.proxyPassword, "")
    }

    func testQueuedJobIncludesAuthSettingsFromModel() throws {
        let isolated = makeIsolatedJobStoreWithURL()
        let outputFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("sc06-auth-output-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .manual
                model.outputFolder = outputFolder.path
                model.authMode = .cookiesFile
                model.cookiesFilePath = "/tmp/cookies.txt"
                model.browserName = "firefox"
            },
            engineUpdateService: nil,
            enableAutomaticEngineChecks: false,
            jobStore: isolated.store
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .queued)

        let pending = try isolated.store.fetchPendingJobs()
        guard let saved = pending.first?.job else {
            XCTFail("Expected queued job payload")
            return
        }

        XCTAssertEqual(saved.authMode, .cookiesFile)
        XCTAssertEqual(saved.cookiesFilePath, "/tmp/cookies.txt")
        XCTAssertEqual(saved.browserName, "firefox")
    }

    func testCompletionDialogAppearsAfterSuccessfulRunWhenEnabled() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation
        viewModel.settingsStore.model.showCompletionDialog = true

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=emit-after-move"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.first?.state == .success
        }
        waitForCondition(timeout: 6.0) {
            viewModel.showingCompletionDialog
        }

        XCTAssertFalse(viewModel.completionDialogFileName.isEmpty)
        XCTAssertTrue(viewModel.completionDialogFileName.hasSuffix(".mp4"))
        XCTAssertFalse(viewModel.completionDialogFileSize.isEmpty)

        viewModel.dismissCompletionDialog()
        XCTAssertFalse(viewModel.showingCompletionDialog)
        XCTAssertEqual(viewModel.completionDialogFileName, "")
        XCTAssertEqual(viewModel.completionDialogFileSize, "")
        XCTAssertNil(viewModel.completionDialogFilePath)
    }

    func testCompletionDialogStaysHiddenWhenDisabled() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation
        viewModel.settingsStore.model.showCompletionDialog = false

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=emit-after-move"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.first?.state == .success
        }

        XCTAssertFalse(viewModel.showingCompletionDialog)
    }

    func testHistoryEntryIncludesDurationAndFileSizeOnSuccess() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=emit-after-move"])

        waitForCondition(timeout: 12.0) {
            viewModel.historyEntries.first?.sourceURL.contains("emit-after-move") == true
        }

        guard let entry = viewModel.historyEntries.first else {
            return XCTFail("Expected a history entry")
        }
        XCTAssertNotNil(entry.durationSeconds)
        XCTAssertGreaterThanOrEqual(entry.durationSeconds ?? -1, 0)
        XCTAssertNotNil(entry.fileSizeBytes)
        XCTAssertGreaterThan(entry.fileSizeBytes ?? 0, 0)
    }

    func testCompletionTruthReconcilesMetadataWhenLogsAreRedacted() {
        let stub = executableURL(named: "yt-dlp-stub")
        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .autoAfterValidation
                model.hidePersonalInformation = true
            }
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=emit-after-move"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.first?.state == .success &&
            viewModel.historyEntries.first != nil
        }

        guard let item = viewModel.queueItems.first,
              let details = viewModel.downloadDetails(for: item.id),
              let history = viewModel.historyEntries.first else {
            return XCTFail("Expected successful queue item, details, and history entry")
        }

        XCTAssertEqual(details.status, "Completed")
        XCTAssertEqual(details.percent, 100, accuracy: 0.01)
        XCTAssertGreaterThan(details.totalBytes, 0)
        XCTAssertGreaterThan(details.downloadedBytes, 0)
        XCTAssertGreaterThanOrEqual(details.speedBps, 0)
        XCTAssertNotNil(history.finalFilePath)
        XCTAssertGreaterThan(history.fileSizeBytes ?? 0, 0)
    }

    func testUnknownTotalProgressUsesOnDiskSizeAndParsesHumanReadableSpeedUnits() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=unknown-total&stub=unknown-total"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.first?.state == .success
        }

        guard let item = viewModel.queueItems.first,
              let details = viewModel.downloadDetails(for: item.id) else {
            return XCTFail("Expected download details for successful item")
        }

        XCTAssertEqual(details.percent, 100, accuracy: 0.01)
        XCTAssertGreaterThan(details.totalBytes, 0)
        XCTAssertEqual(details.speedBps, 2_621_440)
    }

    func testHistoryAppendFailureSurfacesDiskCategoryWithoutCorruptingQueueState() {
        let stub = executableURL(named: "yt-dlp-stub")
        let unwritableHistoryStore = DownloadHistoryStore(
            maxItems: 200,
            fileURL: URL(fileURLWithPath: "/dev/null").appendingPathComponent("history.json")
        )

        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .autoAfterValidation
            },
            historyStore: unwritableHistoryStore
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=append-fail"])

        waitForCondition(timeout: 12.0) {
            viewModel.queueItems.first?.state == .success
        }

        XCTAssertEqual(viewModel.lastErrorCategory, .disk)
        XCTAssertEqual(viewModel.lastErrorMessage, "History persistence failed (append).")
        XCTAssertTrue(viewModel.historyEntries.isEmpty)
        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .success)
    }

    func testHistoryEntryIncludesCopyableCommandSummary() {
        let viewModel = makeRunnerBackedViewModel()
        viewModel.settingsStore.model.jobStartPolicy = .autoAfterValidation
        let url = "https://www.youtube.com/watch?v=0X-b60JjHU8"

        viewModel.startDownload(urls: [url])

        waitForCondition(timeout: 12.0) {
            viewModel.historyEntries.first?.sourceURL == url
        }

        guard let entry = viewModel.historyEntries.first else {
            return XCTFail("Expected a history entry")
        }
        XCTAssertNotNil(entry.commandSummary)
        XCTAssertFalse(entry.commandSummary?.isEmpty ?? true)
    }

    func testSanitizeSensitiveTextRedactsAuthorizationAndBearerToken() {
        let input = "Authorization: Bearer super-secret-token cookies=abc123 token=def456"
        let sanitized = AppViewModel.sanitizeSensitiveTextForSupport(input)

        XCTAssertFalse(sanitized.localizedCaseInsensitiveContains("super-secret-token"))
        XCTAssertFalse(sanitized.contains("abc123"))
        XCTAssertFalse(sanitized.contains("def456"))
        XCTAssertTrue(sanitized.contains("Authorization: <redacted>"))
        XCTAssertTrue(sanitized.contains("cookies=<redacted>"))
        XCTAssertTrue(sanitized.contains("token=<redacted>"))
    }

    func testSanitizeSensitiveTextRedactsMixedSensitiveContent() {
        let input = "URL https://example.com/watch?v=abc path /Users/alex/private token=xyz"
        let sanitized = AppViewModel.sanitizeSensitiveTextForSupport(input)

        XCTAssertFalse(sanitized.contains("https://example.com/watch?v=abc"))
        XCTAssertFalse(sanitized.contains("/Users/alex/private"))
        XCTAssertFalse(sanitized.contains("token=xyz"))
        XCTAssertTrue(sanitized.contains("<redacted-url>"))
        XCTAssertTrue(sanitized.contains("/Users/<redacted>"))
        XCTAssertTrue(sanitized.contains("token=<redacted>"))
    }

    func testUpdateStartAtLoginFailurePresentsAlertMessage() {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) })
        let startup = StartupService(statusProvider: { false }, setter: { _ in false })
        var presentedAlert: (title: String, message: String)?

        let viewModel = AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            jobStore: makeIsolatedJobStore(),
            alertPresenter: { title, message in
                presentedAlert = (title, message)
            }
        )

        let success = viewModel.updateStartAtLogin(true)

        XCTAssertFalse(success)
        XCTAssertEqual(presentedAlert?.title, "Could not update Login Item")
        XCTAssertEqual(
            presentedAlert?.message,
            "macOS rejected the start-at-login request. Check System Settings > General > Login Items."
        )
    }

    func testUpdateStartAtLoginSuccessDoesNotPresentAlert() {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) })
        var enabledState = false
        let startup = StartupService(
            statusProvider: { enabledState },
            setter: { enabled in
                enabledState = enabled
                return true
            }
        )
        var alertCount = 0

        let viewModel = AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            jobStore: makeIsolatedJobStore(),
            alertPresenter: { _, _ in
                alertCount += 1
            }
        )

        let success = viewModel.updateStartAtLogin(true)

        XCTAssertTrue(success)
        XCTAssertEqual(alertCount, 0)
        XCTAssertTrue(viewModel.settingsStore.model.startAtLogin)
    }

    func testRequestOnboardingPostsNotification() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }

        let expectation = expectation(
            forNotification: AppViewModel.openOnboardingNotification,
            object: nil
        )

        viewModel.requestOnboarding()

        wait(for: [expectation], timeout: 1.0)
    }

    func testOpenDownloadsFolderUsesCurrentOutputPath() {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        settings.model.outputFolder = "/tmp/yt-general-output"

        let locator = ToolLocator(scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) })
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        var openedURL: URL?

        let viewModel = AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            downloadsFolderOpener: { openedURL = $0 },
            jobStore: makeIsolatedJobStore()
        )

        viewModel.openDownloadsFolder()

        XCTAssertEqual(openedURL?.path, "/tmp/yt-general-output")
    }

    func testAboutExternalLinksUseInjectedURLOpener() {
        let suite = "AppViewModelInstallStateTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)

        let locator = ToolLocator(scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) })
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        var openedURLs: [URL] = []

        let viewModel = AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            externalURLOpener: { openedURLs.append($0) },
            jobStore: makeIsolatedJobStore()
        )

        viewModel.openBrewWebsite()
        viewModel.openYtDlpDependenciesWebsite()
        viewModel.openSupportedSitesWebsite()
        viewModel.openYtDlpExtractorsWebsite()
        viewModel.openYtDlpFAQWebsite()
        viewModel.openYtDlpPluginsWebsite()
        viewModel.openYtDlpEJSWebsite()

        XCTAssertEqual(
            openedURLs.map(\.absoluteString),
            [
                "https://github.com/yt-dlp/yt-dlp",
                "https://github.com/yt-dlp/yt-dlp?tab=readme-ov-file#dependencies",
                "https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md",
                "https://github.com/yt-dlp/yt-dlp/wiki/Extractors",
                "https://github.com/yt-dlp/yt-dlp/wiki/FAQ",
                "https://github.com/yt-dlp/yt-dlp/wiki/Plugins",
                "https://github.com/yt-dlp/yt-dlp/wiki/EJS"
            ]
        )
    }

    func testExportSupportBundleIncludesExpectedFilesAndRedactsSensitiveDiagnostics() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        let installMarker = "install-log-marker-\(UUID().uuidString)"
        let runMarker = "run-log-marker-\(UUID().uuidString)"

        let logsDirectory = appSupportLogsDirectory()
        try? FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
        let installLogURL = logsDirectory.appendingPathComponent("install.log")
        try? installMarker.write(to: installLogURL, atomically: true, encoding: .utf8)

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        viewModel.currentJob = job
        let runLogURL = viewModel.logFileURL(for: job)
        try? runMarker.write(to: runLogURL, atomically: true, encoding: .utf8)

        viewModel.installDiagnostics = [
            InstallDiagnosticEntry(
                level: .error,
                timestamp: Date(),
                message: "Authorization: Bearer super-secret cookies=abc123 token=def456 /Users/alex/private https://example.com/watch?v=abc",
                suggestedAction: nil
            )
        ]

        guard let bundleURL = viewModel.exportSupportBundle() else {
            XCTFail("Expected support bundle export to succeed")
            return
        }

        let debugURL = bundleURL.appendingPathComponent("debug-info.txt")
        let copiedInstallLogURL = bundleURL.appendingPathComponent("install.log")
        let copiedRunLogURL = bundleURL.appendingPathComponent("yt-dlp.log")

        XCTAssertTrue(FileManager.default.fileExists(atPath: debugURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedInstallLogURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: copiedRunLogURL.path))

        let copiedInstallText = (try? String(contentsOf: copiedInstallLogURL)) ?? ""
        let copiedRunText = (try? String(contentsOf: copiedRunLogURL)) ?? ""
        XCTAssertTrue(copiedInstallText.contains(installMarker))
        XCTAssertTrue(copiedRunText.contains(runMarker))

        let debugInfo = (try? String(contentsOf: debugURL)) ?? ""
        XCTAssertFalse(debugInfo.localizedCaseInsensitiveContains("super-secret"))
        XCTAssertFalse(debugInfo.contains("abc123"))
        XCTAssertFalse(debugInfo.contains("def456"))
        XCTAssertFalse(debugInfo.contains("/Users/alex/private"))
        XCTAssertFalse(debugInfo.contains("https://example.com/watch?v=abc"))
        XCTAssertTrue(debugInfo.contains("Authorization: <redacted>"))
        XCTAssertTrue(debugInfo.contains("cookies=<redacted>"))
        XCTAssertTrue(debugInfo.contains("token=<redacted>"))
        XCTAssertTrue(debugInfo.contains("/Users/<redacted>"))
        XCTAssertTrue(debugInfo.contains("<redacted-url>"))
    }

    func testExportSupportBundleRedactsCopiedLogsWhenHidePersonalInformationEnabled() {
        let viewModel = makeViewModel(
            scan: {
                (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.hidePersonalInformation = true
            }
        )

        let logsDirectory = appSupportLogsDirectory()
        try? FileManager.default.createDirectory(at: logsDirectory, withIntermediateDirectories: true)

        let installSecret = "Authorization: Bearer super-secret https://example.com/private token=abc123"
        let installLogURL = logsDirectory.appendingPathComponent("install.log")
        try? installSecret.write(to: installLogURL, atomically: true, encoding: .utf8)

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        job.hidePersonalInformation = true
        viewModel.currentJob = job

        let runSecret = "--cookies /Users/fadelwaheed/cookies.txt https://example.com/watch?v=private"
        let runLogURL = viewModel.logFileURL(for: job)
        try? runSecret.write(to: runLogURL, atomically: true, encoding: .utf8)

        guard let bundleURL = viewModel.exportSupportBundle() else {
            XCTFail("Expected support bundle export to succeed")
            return
        }

        let copiedInstallLog = (try? String(contentsOf: bundleURL.appendingPathComponent("install.log"))) ?? ""
        let copiedRunLog = (try? String(contentsOf: bundleURL.appendingPathComponent("yt-dlp.log"))) ?? ""

        XCTAssertFalse(copiedInstallLog.localizedCaseInsensitiveContains("super-secret"))
        XCTAssertFalse(copiedInstallLog.contains("https://example.com/private"))
        XCTAssertFalse(copiedInstallLog.contains("abc123"))
        XCTAssertTrue(copiedInstallLog.contains("Authorization: <redacted>"))
        XCTAssertTrue(copiedInstallLog.contains("<redacted-url>"))
        XCTAssertTrue(copiedInstallLog.contains("token=<redacted>"))

        XCTAssertFalse(copiedRunLog.contains("/Users/fadelwaheed/cookies.txt"))
        XCTAssertFalse(copiedRunLog.contains("https://example.com/watch?v=private"))
        XCTAssertTrue(copiedRunLog.contains("/Users/<redacted>"))
        XCTAssertTrue(copiedRunLog.contains("<redacted-url>"))
    }

    func testPauseAfterCurrentStopsQueueAdvanceUntilResume() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1",
            "https://www.youtube.com/watch?v=o62D7cX3hs4"
        ])

        waitForCondition {
            viewModel.queueItems.count == 2 && viewModel.queueItems[0].state == .running
        }

        viewModel.pauseAfterCurrent()
        XCTAssertTrue(viewModel.settingsStore.model.pauseQueueAfterCurrent)

        waitForCondition {
            viewModel.queueItems.count == 2 && viewModel.queueItems[0].state == .success
        }
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        XCTAssertEqual(viewModel.queueItems[1].state, .queued)
        XCTAssertFalse(viewModel.isQueueRunning)
        XCTAssertTrue(viewModel.isQueuePaused)

        viewModel.resumeQueue()

        waitForCondition {
            viewModel.queueItems.count == 2 && viewModel.queueItems[1].state == .success
        }
        XCTAssertFalse(viewModel.isQueuePaused)
        XCTAssertFalse(viewModel.settingsStore.model.pauseQueueAfterCurrent)
    }

    func testPauseAfterCurrentClearsPersistedFlagWhenQueueDrains() {
        let viewModel = makeRunnerBackedViewModel()

        viewModel.startDownload(urls: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item-1"
        ])

        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .running
        }

        viewModel.pauseAfterCurrent()
        XCTAssertTrue(viewModel.settingsStore.model.pauseQueueAfterCurrent)

        waitForCondition {
            viewModel.queueItems.count == 1 && viewModel.queueItems[0].state == .success
        }

        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertFalse(viewModel.isQueuePaused)
        XCTAssertFalse(viewModel.settingsStore.model.pauseQueueAfterCurrent)
    }

    func testQueuePersistsPostProcessingLifecycleEvent() {
        let stub = executableURL(named: "yt-dlp-stub")
        let isolated = makeIsolatedJobStoreWithURL()
        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            jobStore: isolated.store
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])

        waitForCondition {
            viewModel.queueItems.first?.state == .success
        }

        guard let jobID = viewModel.queueItems.first?.id else {
            XCTFail("Expected completed queue item")
            return
        }
        XCTAssertTrue(eventExists(databaseURL: isolated.url, jobID: jobID, eventType: "state:postprocessing"))
    }

    func testRestorePendingInFlightStateRequeuesInsteadOfLeavingRunning() throws {
        let isolated = makeIsolatedJobStore()
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        try isolated.enqueue(job)
        try isolated.updateState(jobID: job.id, state: .preparing, lastError: nil)
        try isolated.updateState(jobID: job.id, state: .downloading, lastError: nil)

        let viewModel = makeViewModel(
            scan: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            jobStore: isolated
        )

        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .queued)
    }

    func testRestorePendingQueueAutoResumesWhenToolsAreAvailable() throws {
        let isolated = makeIsolatedJobStore()
        let stub = executableURL(named: "yt-dlp-stub")
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        try isolated.enqueue(job)
        try isolated.updateState(jobID: job.id, state: .preparing, lastError: nil)
        try isolated.updateState(jobID: job.id, state: .downloading, lastError: nil)
        try isolated.updateState(jobID: job.id, state: .postprocessing, lastError: nil)

        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            jobStore: isolated
        )

        waitForCondition {
            guard let state = viewModel.queueItems.first?.state else { return false }
            return state == .success || state == .failed || state == .canceled
        }
        XCTAssertEqual(viewModel.queueItems.first?.state, .success)
    }

    func testRestorePendingLegacyRedactedPayloadMarksFailedAndSkipsResume() throws {
        let isolated = makeIsolatedJobStore()
        var legacyJob = DownloadJob(urls: ["<redacted>"])
        legacyJob.outputFolder = "<redacted>"
        try isolated.enqueue(legacyJob)
        try isolated.updateState(jobID: legacyJob.id, state: .preparing, lastError: nil)
        try isolated.updateState(jobID: legacyJob.id, state: .downloading, lastError: nil)

        let viewModel = makeViewModel(
            scan: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            jobStore: isolated
        )

        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .failed)
        XCTAssertEqual(viewModel.queuedPayloadCount, 0)
        XCTAssertTrue(viewModel.queueItems.first?.lastErrorMessage?.contains("redacted payload") == true)
    }

    func testRestorePendingRedactedSecretsPayloadMarksFailedAndSkipsResume() throws {
        let isolated = makeIsolatedJobStore()
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.hidePersonalInformation = true
        job.cookiesFilePath = "/tmp/cookies.txt"
        try isolated.enqueue(job)
        try isolated.updateState(jobID: job.id, state: .preparing, lastError: nil)
        try isolated.updateState(jobID: job.id, state: .downloading, lastError: nil)

        let viewModel = makeViewModel(
            scan: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            jobStore: isolated
        )

        XCTAssertEqual(viewModel.queueItems.count, 1)
        XCTAssertEqual(viewModel.queueItems.first?.state, .failed)
        XCTAssertEqual(viewModel.queuedPayloadCount, 0)
        XCTAssertTrue(viewModel.queueItems.first?.lastErrorMessage?.contains("sensitive credentials") == true)
    }

    func testEngineUpdateFailureTelemetryCounterHonorsOptIn() throws {
        let updaterDisabled = FakeEngineUpdater()
        updaterDisabled.checkErrorByChannel[.stable] = URLError(.badServerResponse)
        let storeDisabled = makeIsolatedJobStore()
        let viewModelDisabled = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.telemetryOptIn = false
                model.engineUpdatePolicy = .manualCheck
            },
            engineUpdateService: updaterDisabled,
            jobStore: storeDisabled
        )
        viewModelDisabled.triggerEngineUpdateCheck()
        waitForCondition {
            viewModelDisabled.engineUpdateStatus == "Engine update check failed"
        }
        let countersDisabled = try storeDisabled.fetchTelemetryCounters()
        XCTAssertNil(countersDisabled["engine_update_failure"])

        let updaterEnabled = FakeEngineUpdater()
        updaterEnabled.checkErrorByChannel[.stable] = URLError(.badServerResponse)
        let storeEnabled = makeIsolatedJobStore()
        let viewModelEnabled = makeViewModel(
            scan: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.telemetryOptIn = true
                model.engineUpdatePolicy = .manualCheck
            },
            engineUpdateService: updaterEnabled,
            jobStore: storeEnabled
        )
        viewModelEnabled.triggerEngineUpdateCheck()
        waitForCondition {
            viewModelEnabled.engineUpdateStatus == "Engine update check failed"
        }
        let countersEnabled = try storeEnabled.fetchTelemetryCounters()
        XCTAssertEqual(countersEnabled["engine_update_failure"], 1)
    }

    func testChangingEngineChannelClearsCachedToolPaths() {
        let viewModel = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: nil
                )
            },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.engineUpdatePolicy = .manualCheck
                model.engineChannel = .stable
            }
        )
        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        waitForCondition {
            viewModel.toolPathsForTesting != nil
        }

        viewModel.settingsStore.model.engineChannel = .nightly
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))

        XCTAssertNil(viewModel.toolPathsForTesting)
    }

    func testMenuBarGlanceShowsPausedQueueStateAndRecoveryResumes() {
        let viewModel = makeViewModel {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
        viewModel.queueItems = [
            QueueItem(
                id: UUID(),
                url: "https://example.com/a",
                createdAt: Date(),
                attemptCount: 0,
                state: .queued,
                lastErrorMessage: nil
            )
        ]
        viewModel.pauseAfterCurrent()

        XCTAssertEqual(viewModel.menuBarGlanceState.shortText, "Paused")
        XCTAssertTrue(viewModel.menuBarGlanceState.detailText.contains("Queue paused"))
        XCTAssertEqual(viewModel.menuBarGlanceState.recoveryTitle, "Resume Queue")

        let handled = viewModel.performMenuBarRecoveryAction()
        XCTAssertTrue(handled)
        XCTAssertFalse(viewModel.isQueuePaused)
    }

    func testPausedJobWithPartialFileIsResumableInProMode() {
        let stub = executableURL(named: "yt-dlp-stub")
        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.appMode = .pro
                model.jobStartPolicy = .manual
            }
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        guard let jobID = viewModel.queueItems.first?.id else {
            XCTFail("Expected queued job")
            return
        }

        let partialDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("tmp", isDirectory: true)
            .appendingPathComponent(jobID.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: partialDirectory, withIntermediateDirectories: true)
        let partialFile = partialDirectory.appendingPathComponent("segment.part")
        XCTAssertTrue(FileManager.default.createFile(atPath: partialFile.path, contents: Data("partial".utf8)))

        viewModel.pauseQueueItem(jobID)
        XCTAssertEqual(viewModel.queueItems.first?.state, .paused)
        XCTAssertTrue(viewModel.isJobResumable(jobID: jobID))
    }

    func testPausedJobWithoutPartialFileIsNotResumable() {
        let stub = executableURL(named: "yt-dlp-stub")
        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.appMode = .pro
                model.jobStartPolicy = .manual
            }
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        guard let jobID = viewModel.queueItems.first?.id else {
            XCTFail("Expected queued job")
            return
        }

        viewModel.pauseQueueItem(jobID)
        XCTAssertFalse(viewModel.isJobResumable(jobID: jobID))
    }

    func testRemoveAndDeletePartialFilesRemovesOutputAndTempArtifacts() throws {
        let stub = executableURL(named: "yt-dlp-stub")
        let outputFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent("remove-partials-output-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)

        let viewModel = makeViewModel(
            scan: { (ytDlp: stub, ffmpeg: stub, aria2c: nil) },
            recentJobs: RecentJobsStore(
                maxItems: 20,
                fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
            ),
            configureSettings: { model in
                model.jobStartPolicy = .manual
                model.outputFolder = outputFolder.path
            }
        )

        viewModel.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        guard let jobID = viewModel.queueItems.first?.id else {
            XCTFail("Expected queued job")
            return
        }

        let tempPartialDirectory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("tmp", isDirectory: true)
            .appendingPathComponent(jobID.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: tempPartialDirectory, withIntermediateDirectories: true)
        let tempPartFile = tempPartialDirectory.appendingPathComponent("segment.part")
        XCTAssertTrue(FileManager.default.createFile(atPath: tempPartFile.path, contents: Data("tmp".utf8)))

        let outputPartFile = outputFolder.appendingPathComponent("video.part")
        let outputFragFile = outputFolder.appendingPathComponent("video.frag")
        let outputYtdlFile = outputFolder.appendingPathComponent("video.ytdl")
        XCTAssertTrue(FileManager.default.createFile(atPath: outputPartFile.path, contents: Data("part".utf8)))
        XCTAssertTrue(FileManager.default.createFile(atPath: outputFragFile.path, contents: Data("frag".utf8)))
        XCTAssertTrue(FileManager.default.createFile(atPath: outputYtdlFile.path, contents: Data("ytdl".utf8)))

        viewModel.removeAndDeletePartialFiles(for: jobID)

        XCTAssertFalse(viewModel.queueItems.contains(where: { $0.id == jobID }))
        XCTAssertFalse(FileManager.default.fileExists(atPath: tempPartFile.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputPartFile.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputFragFile.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: outputYtdlFile.path))
    }

    func testInstallCommandPreviewUsesManagedDependencySummary() {
        let locator = ToolLocator(
            scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/opt/homebrew/bin/brew") },
            whichOverride: { _ in nil },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let recentJobs = RecentJobsStore(
            maxItems: 20,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
        )
        let viewModel = makeViewModel(toolLocator: locator, recentJobs: recentJobs)

        let command = viewModel.installCommandPreview()

        XCTAssertTrue(command.contains("Managed install from app bundle"))
        XCTAssertTrue(command.contains("yt-dlp"))
        XCTAssertTrue(command.contains("ffmpeg"))
        XCTAssertTrue(command.contains("aria2c"))
        XCTAssertTrue(command.contains("ffprobe"))
        XCTAssertTrue(command.contains("deno"))
        XCTAssertTrue(command.contains("node"))
        XCTAssertFalse(command.contains("brew"))
        XCTAssertFalse(command.contains("npm install"))
    }

    func testUpdateCommandPreviewUsesManagedUpdateSummary() {
        let locator = ToolLocator(
            scanOverride: { (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/opt/homebrew/bin/brew") },
            whichOverride: { _ in nil },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let recentJobs = RecentJobsStore(
            maxItems: 20,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
        )
        let viewModel = makeViewModel(toolLocator: locator, recentJobs: recentJobs)

        let command = viewModel.updateCommandPreview()

        XCTAssertTrue(command.contains("Managed update-all from app bundle"))
        XCTAssertTrue(command.contains("signed yt-dlp update check/apply"))
        XCTAssertFalse(command.contains("npm install"))
        XCTAssertFalse(command.contains("brew"))
    }

    func testInstallCommandPreviewOmitsNodeWhenFallbackAlreadyInstalled() {
        let locator = ToolLocator(
            scanOverride: { (ytDlp: nil, ffmpeg: nil, aria2c: nil) },
            brewOverride: { URL(fileURLWithPath: "/opt/homebrew/bin/brew") },
            whichOverride: { name in
                name == "node" ? URL(fileURLWithPath: "/usr/local/bin/node") : nil
            },
            preferredPathsOverride: { _, _ in [] },
            runtimeManager: nil,
            argumentsProvider: { [] }
        )
        let recentJobs = RecentJobsStore(
            maxItems: 20,
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
        )
        let viewModel = makeViewModel(toolLocator: locator, recentJobs: recentJobs)

        let command = viewModel.installCommandPreview()

        XCTAssertTrue(command.contains("Managed install from app bundle"))
        XCTAssertTrue(command.contains("deno"))
        XCTAssertFalse(command.contains("node"))
        XCTAssertFalse(command.contains("brew"))
    }
}
