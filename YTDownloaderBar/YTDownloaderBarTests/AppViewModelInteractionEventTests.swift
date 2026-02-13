import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelInteractionEventTests: XCTestCase {
    private func makeViewModel(scan: @escaping () -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)) -> AppViewModel {
        let suite = "AppViewModelInteractionEventTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let settings = SettingsStore(defaults: defaults)
        let locator = ToolLocator(scanOverride: scan)
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })
        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup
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
}
