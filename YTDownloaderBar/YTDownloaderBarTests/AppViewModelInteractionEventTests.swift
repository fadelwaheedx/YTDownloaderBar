import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelInteractionEventTests: XCTestCase {
    private final class StubPreflightService: SitePreflighting {
        let snapshot: SiteCapabilitySnapshot

        init(snapshot: SiteCapabilitySnapshot = .unknown) {
            self.snapshot = snapshot
        }

        func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot {
            snapshot
        }
    }

    private func makeViewModel(
        scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?),
        preflightService: SitePreflighting = StubPreflightService(),
        pinService: PINService? = nil,
        safetyAuditStore: SafetyAuditStore? = nil,
        nowProvider: @escaping () -> Date = Date.init
    ) -> AppViewModel {
        let suite = "AppViewModelInteractionEventTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        let jobStore = makeIsolatedJobStore()
        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            preflightService: preflightService,
            pinService: pinService,
            safetyAuditStore: safetyAuditStore,
            jobStore: jobStore,
            nowProvider: nowProvider
        )
    }

    private func makeIsolatedJobStore(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("appvm-interaction-store-\(UUID().uuidString).sqlite3")
        do {
            return try DownloadJobStore(databaseURL: dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            return try! DownloadJobStore(
                databaseURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("appvm-interaction-store-fallback-\(UUID().uuidString).sqlite3")
            )
        }
    }

    private func makeViewModelWithMissingYTDlp() -> AppViewModel {
        makeViewModel {
            (ytDlp: nil, ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        }
    }

    private func makeViewModelWithToolsPresent() -> AppViewModel {
        makeViewModel {
            (
                ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                aria2c: URL(fileURLWithPath: "/usr/bin/true")
            )
        }
    }

    private func makeSafetyAuditStore() -> SafetyAuditStore {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("safety-audit-\(UUID().uuidString).json")
        return SafetyAuditStore(fileURL: fileURL, maxEntries: 500)
    }

    func testMissingToolEmitsOpenOnboardingEvent() {
        let vm = makeViewModelWithMissingYTDlp()
        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(vm.pendingInteractionEvent, .openOnboarding)
    }

    func testInvalidURLMixEmitsDecisionEvent() {
        let vm = makeViewModelWithToolsPresent()
        vm.startDownload(urls: ["notaurl", "https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(vm.pendingInteractionEvent, .confirmInvalidURLs)
    }

    func testManualStartPolicyQueuesWithoutAutoRun() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertTrue(vm.isQueuePaused)
        XCTAssertEqual(vm.queueReadyCount, 1)
        XCTAssertEqual(vm.queueRunningCount, 0)
    }

    func testSafetyModeOffAllowsBlockedURL() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .off
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.startDownload(urls: ["https://www.onlyfans.com/example"])

        XCTAssertNil(vm.pendingInteractionEvent)
        XCTAssertEqual(vm.queueReadyCount, 1)
    }

    func testPlaylistPreflightDefaultsModeToFullAndRequiresLargeConfirmation() async {
        let playlistSnapshot = SiteCapabilitySnapshot(
            siteName: "YouTube",
            extractorKey: "Youtube",
            domain: "youtube.com",
            isPlaylistDetected: true,
            playlistCount: 120,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: true,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: true,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high
        )
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            preflightService: StubPreflightService(snapshot: playlistSnapshot)
        )
        vm.settingsStore.model.playlistMode = .single
        vm.syncInputAnalysis(raw: "https://www.youtube.com/playlist?list=PL123")
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertEqual(vm.settingsStore.model.playlistMode, .full)
        XCTAssertTrue(vm.largePlaylistConfirmationRequired)
    }

    func testPreflightAgeLimitBlocksBalancedStart() async {
        let snapshot = SiteCapabilitySnapshot(
            siteName: "YouTube",
            extractorKey: "Youtube",
            domain: "youtube.com",
            isPlaylistDetected: false,
            playlistCount: nil,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: true,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: true,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high,
            title: "Restricted clip",
            descriptionText: "Age restricted",
            tags: ["music"],
            ageLimit: 18
        )
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            preflightService: StubPreflightService(snapshot: snapshot)
        )
        vm.settingsStore.model.safetyMode = .balanced
        vm.settingsStore.model.jobStartPolicy = .manual
        let url = "https://www.youtube.com/watch?v=0X-b60JjHU8"

        vm.syncInputAnalysis(raw: url)
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(url))

        vm.startDownload(urls: [url])
        XCTAssertEqual(vm.queueReadyCount, 0)
        if case .some(.showMissingDependency(let message)) = vm.pendingInteractionEvent {
            XCTAssertTrue(message.localizedCaseInsensitiveContains("blocked"))
        } else {
            XCTFail("Expected safety blocking event")
        }
    }

    func testPreflightMetadataKeywordsAreUsedBySafetyPolicy() async {
        let snapshot = SiteCapabilitySnapshot(
            siteName: "YouTube",
            extractorKey: "Youtube",
            domain: "youtube.com",
            isPlaylistDetected: false,
            playlistCount: nil,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: true,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: true,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high,
            title: "VIPPrivate interview",
            descriptionText: "behind the scenes",
            tags: ["music"],
            ageLimit: nil
        )
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            preflightService: StubPreflightService(snapshot: snapshot)
        )
        vm.settingsStore.model.safetyMode = .balanced
        vm.settingsStore.model.jobStartPolicy = .manual
        vm.settingsStore.model.safetyPolicy.keywordFilters = ["vipprivate"]
        let url = "https://www.youtube.com/watch?v=0X-b60JjHU8"

        vm.syncInputAnalysis(raw: url)
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(url))

        vm.startDownload(urls: [url])
        XCTAssertEqual(vm.queueReadyCount, 0)
    }

    func testStrictModeBlocksWhenAllowlistNotConfigured() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertEqual(vm.queueReadyCount, 0)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains("https://www.youtube.com/watch?v=0X-b60JjHU8"))
        if case .some(.showMissingDependency(let message)) = vm.pendingInteractionEvent {
            XCTAssertFalse(message.isEmpty)
        } else {
            XCTFail("Expected blocking alert event")
        }
    }

    func testStrictModeAllowsAllowlistedDomain() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        vm.settingsStore.model.jobStartPolicy = .manual
        vm.settingsStore.model.safetyPolicy.allowlistDomains = ["youtube.com"]

        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertNil(vm.pendingInteractionEvent)
        XCTAssertEqual(vm.queueReadyCount, 1)
    }

    func testStrictOverrideWithPINAllowsSingleStart() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        vm.settingsStore.model.jobStartPolicy = .manual

        XCTAssertTrue(vm.configureStrictPIN("1234"))
        vm.requestStrictOverride(pin: "1234")
        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertEqual(vm.queueReadyCount, 1)
        XCTAssertTrue(vm.isStrictOverrideActive)
    }

    func testBalancedOverrideAllowsSingleBlockedStartThenResets() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .balanced
        vm.settingsStore.model.jobStartPolicy = .manual
        let blockedA = "https://www.pornhub.com/view_video.php?viewkey=abc123"
        let blockedB = "https://www.onlyfans.com/example"

        vm.startDownload(urls: [blockedA])
        XCTAssertEqual(vm.queueReadyCount, 0)

        vm.requestBalancedOverrideOnce()
        vm.startDownload(urls: [blockedA])
        XCTAssertEqual(vm.queueReadyCount, 1)
        if let queueID = vm.queueItems.first?.id {
            vm.removeQueueItem(queueID)
        }

        vm.startDownload(urls: [blockedB])
        XCTAssertEqual(vm.queueReadyCount, 0)
        if case .some(.showMissingDependency(let message)) = vm.pendingInteractionEvent {
            XCTAssertTrue(message.localizedCaseInsensitiveContains("blocked"))
        } else {
            XCTFail("Expected blocked safety warning after override consumption")
        }
    }

    func testStrictOverrideWithInvalidPINShowsRemainingAttempts() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        XCTAssertTrue(vm.configureStrictPIN("1234"))

        vm.requestStrictOverride(pin: "0000")

        XCTAssertTrue(vm.strictOverrideStatusMessage?.contains("attempts remaining") == true)
        XCTAssertFalse(vm.isStrictOverrideActive)
    }

    func testStrictOverrideLocksAfterFiveInvalidAttempts() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        XCTAssertTrue(vm.configureStrictPIN("1234"))
        for _ in 0..<5 {
            vm.requestStrictOverride(pin: "0000")
        }

        XCTAssertTrue(vm.strictOverrideStatusMessage?.contains("PIN locked") == true)
        XCTAssertFalse(vm.isStrictOverrideActive)
    }

    func testBlockedStrictStartAuditsSpecificReasonCode() {
        let auditStore = makeSafetyAuditStore()
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            safetyAuditStore: auditStore
        )
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        let event = auditStore.recent(limit: 1).first
        XCTAssertEqual(event?.decision, .block)
        XCTAssertEqual(event?.reasonCode, .strictAllowlistNotConfigured)
    }

    func testAddingBlockedDomainToAllowlistUnblocksInputAnalysis() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly

        let raw = "https://www.youtube.com/watch?v=0X-b60JjHU8"
        vm.syncInputAnalysis(raw: raw)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(raw))

        vm.addBlockedURLDomainToAllowlist(raw)

        XCTAssertFalse(vm.latestInputAnalysis.blockedLinks.contains(raw))
        XCTAssertTrue(vm.latestInputAnalysis.readyLinks.contains(raw))
    }

    func testAddingBlockedDomainToAllowlistWritesAuditEvent() {
        let auditStore = makeSafetyAuditStore()
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            safetyAuditStore: auditStore
        )
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        let raw = "https://www.youtube.com/watch?v=0X-b60JjHU8"
        vm.syncInputAnalysis(raw: raw)

        vm.addBlockedURLDomainToAllowlist(raw)

        let latest = auditStore.recent(limit: 1).first
        XCTAssertEqual(latest?.decision, .warn)
        XCTAssertEqual(latest?.domain, "youtube.com")
    }
}
