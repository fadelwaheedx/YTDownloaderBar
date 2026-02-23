import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelInteractionEventTests: XCTestCase {
    private final class StubPreflightService: SitePreflighting {
        let snapshot: SiteCapabilitySnapshot
        let snapshotsByURL: [String: SiteCapabilitySnapshot]
        private let lock = NSLock()
        private var _probedURLs: [String] = []

        init(
            snapshot: SiteCapabilitySnapshot = .unknown,
            snapshotsByURL: [String: SiteCapabilitySnapshot] = [:]
        ) {
            self.snapshot = snapshot
            self.snapshotsByURL = snapshotsByURL
        }

        func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot {
            lock.lock()
            _probedURLs.append(url)
            lock.unlock()
            return snapshotsByURL[url] ?? snapshot
        }

        func hasProbed(_ url: String) -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return _probedURLs.contains(url)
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

    func testSafetyModeOffIsEnforcedAsBalancedAndBlocksAdultURL() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .off
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.startDownload(urls: ["https://www.onlyfans.com/example"])

        XCTAssertEqual(vm.queueReadyCount, 0)
        if case .some(.showMissingDependency(let message)) = vm.pendingInteractionEvent {
            XCTAssertTrue(message.localizedCaseInsensitiveContains("blocked"))
        } else {
            XCTFail("Expected blocked safety warning")
        }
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

    func testConfirmLargePlaylistDownloadClearsConfirmationGateAndAllowsQueueing() async {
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
        vm.settingsStore.model.jobStartPolicy = .manual
        vm.syncInputAnalysis(raw: "https://www.youtube.com/playlist?list=PL123")
        try? await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(vm.largePlaylistConfirmationRequired)

        vm.confirmLargePlaylistDownload()
        XCTAssertFalse(vm.largePlaylistConfirmationRequired)

        vm.startDownload(urls: ["https://www.youtube.com/playlist?list=PL123"])
        XCTAssertEqual(vm.queueReadyCount, 1)
    }

    func testPlaylistRangeSummaryUsesRangeBounds() async {
        let playlistSnapshot = SiteCapabilitySnapshot(
            siteName: "YouTube",
            extractorKey: "Youtube",
            domain: "youtube.com",
            isPlaylistDetected: true,
            playlistCount: 42,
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
        vm.settingsStore.model.playlistMode = .range
        vm.settingsStore.model.playlistStart = 3
        vm.settingsStore.model.playlistEnd = 7

        vm.syncInputAnalysis(raw: "https://www.youtube.com/playlist?list=PL123")
        try? await Task.sleep(nanoseconds: 100_000_000)

        XCTAssertTrue(vm.whatWillHappenSummary.contains("Range 3-7"))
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

    func testBatchInputUsesPerURLPreflightSafetyContext() async {
        let urlA = "https://example.com/clean"
        let urlB = "https://example.com/restricted"
        let cleanSnapshot = SiteCapabilitySnapshot(
            siteName: "Example",
            extractorKey: "Generic",
            domain: "example.com",
            isPlaylistDetected: false,
            playlistCount: nil,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: false,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: false,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high,
            title: "General clip",
            descriptionText: "Safe content",
            tags: ["safe"],
            ageLimit: nil
        )
        let ageRestrictedSnapshot = SiteCapabilitySnapshot(
            siteName: "Example",
            extractorKey: "Generic",
            domain: "example.com",
            isPlaylistDetected: false,
            playlistCount: nil,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: false,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: false,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high,
            title: "Restricted clip",
            descriptionText: "Age-gated",
            tags: ["safe"],
            ageLimit: 18
        )
        let preflight = StubPreflightService(
            snapshot: .unknown,
            snapshotsByURL: [
                urlA: cleanSnapshot,
                urlB: ageRestrictedSnapshot,
            ]
        )
        let vm = makeViewModel(
            scan: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: URL(fileURLWithPath: "/usr/bin/true")
                )
            },
            preflightService: preflight
        )
        vm.settingsStore.model.safetyMode = .balanced
        vm.settingsStore.model.jobStartPolicy = .manual

        vm.syncInputAnalysis(raw: "\(urlA)\n\(urlB)")
        try? await Task.sleep(nanoseconds: 150_000_000)

        XCTAssertTrue(preflight.hasProbed(urlA))
        XCTAssertTrue(preflight.hasProbed(urlB))
        XCTAssertTrue(vm.latestInputAnalysis.readyLinks.contains(urlA))
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(urlB))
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

    func testStrictOverrideWithPINIsDisabledByCoreOnlyPolicy() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        vm.settingsStore.model.jobStartPolicy = .manual

        XCTAssertFalse(vm.configureStrictPIN("1234"))
        vm.requestStrictOverride(pin: "1234")
        vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        XCTAssertEqual(vm.queueReadyCount, 0)
        XCTAssertFalse(vm.isStrictOverrideActive)
        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
    }

    func testBalancedOverrideIsDisabledAndBlockedURLRemainsBlocked() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .balanced
        vm.settingsStore.model.jobStartPolicy = .manual
        let blockedA = "https://www.pornhub.com/view_video.php?viewkey=abc123"

        vm.startDownload(urls: [blockedA])
        XCTAssertEqual(vm.queueReadyCount, 0)

        vm.requestBalancedOverrideOnce()
        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
        vm.startDownload(urls: [blockedA])
        XCTAssertEqual(vm.queueReadyCount, 0)
        if case .some(.showMissingDependency(let message)) = vm.pendingInteractionEvent {
            XCTAssertTrue(message.localizedCaseInsensitiveContains("blocked"))
        } else {
            XCTFail("Expected blocked safety warning")
        }
    }

    func testStrictOverrideWithInvalidPINShowsOverridesDisabledMessage() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        XCTAssertFalse(vm.configureStrictPIN("1234"))

        vm.requestStrictOverride(pin: "0000")

        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
        XCTAssertFalse(vm.isStrictOverrideActive)
    }

    func testConfigureStrictPINIsDisabledByCoreOnlyPolicy() {
        let vm = makeViewModelWithToolsPresent()

        XCTAssertFalse(vm.configureStrictPIN("12"))
        XCTAssertFalse(vm.isStrictPINConfigured)
        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
    }

    func testRequestStrictOverrideOutsideStrictModeShowsOverridesDisabledMessage() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .balanced
        XCTAssertFalse(vm.configureStrictPIN("1234"))

        vm.requestStrictOverride(pin: "1234")

        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
        XCTAssertFalse(vm.isStrictOverrideActive)
    }

    func testStrictOverrideRepeatedAttemptsRemainDisabled() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly
        XCTAssertFalse(vm.configureStrictPIN("1234"))
        for _ in 0..<5 {
            vm.requestStrictOverride(pin: "0000")
        }

        XCTAssertEqual(vm.strictOverrideStatusMessage, "Overrides are disabled. Adult-content blocking is always enforced.")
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

    func testAddingBlockedDomainToAllowlistNoOpsInCoreOnlyPolicy() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .strictAllowlistOnly

        let raw = "https://www.youtube.com/watch?v=0X-b60JjHU8"
        vm.syncInputAnalysis(raw: raw)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(raw))

        vm.addBlockedURLDomainToAllowlist(raw)

        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.contains(raw))
        XCTAssertFalse(vm.latestInputAnalysis.readyLinks.contains(raw))
        XCTAssertEqual(vm.strictOverrideStatusMessage, "Allowlist actions are not available in the UI. Edit policy through managed configuration.")
    }

    func testAddingBlockedDomainToAllowlistDoesNotWriteAuditEvent() {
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
        XCTAssertNil(latest)
        XCTAssertEqual(vm.strictOverrideStatusMessage, "Allowlist actions are not available in the UI. Edit policy through managed configuration.")
    }

    func testBlockedInputCleanupFlowsKeepAllowedRemoveBlockedAndClear() {
        let vm = makeViewModelWithToolsPresent()
        vm.settingsStore.model.safetyMode = .balanced
        let mixed = "https://www.youtube.com/watch?v=0X-b60JjHU8\nhttps://www.pornhub.com/view_video.php?viewkey=abc123"

        vm.syncInputAnalysis(raw: mixed)
        XCTAssertEqual(vm.latestInputAnalysis.readyLinks.count, 1)
        XCTAssertEqual(vm.latestInputAnalysis.blockedLinks.count, 1)

        let keepAllowedOnly = vm.latestInputAnalysis.readyLinks.joined(separator: "\n")
        vm.syncInputAnalysis(raw: keepAllowedOnly)
        XCTAssertEqual(vm.latestInputAnalysis.readyLinks.count, 1)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.isEmpty)

        vm.syncInputAnalysis(raw: mixed)
        let removeBlocked = vm.latestInputAnalysis.rows
            .filter { $0.state != .blocked }
            .map(\.token)
            .joined(separator: "\n")
        vm.syncInputAnalysis(raw: removeBlocked)
        XCTAssertEqual(vm.latestInputAnalysis.readyLinks.count, 1)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.isEmpty)

        vm.syncInputAnalysis(raw: "")
        XCTAssertTrue(vm.latestInputAnalysis.rows.isEmpty)
        XCTAssertTrue(vm.latestInputAnalysis.readyLinks.isEmpty)
        XCTAssertTrue(vm.latestInputAnalysis.blockedLinks.isEmpty)
    }
}
