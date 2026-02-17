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
        preflightService: SitePreflighting = StubPreflightService()
    ) -> AppViewModel {
        let suite = "AppViewModelInteractionEventTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            preflightService: preflightService
        )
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
}
