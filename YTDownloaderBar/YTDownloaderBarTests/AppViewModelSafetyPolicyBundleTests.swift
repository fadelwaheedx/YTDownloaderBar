import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelSafetyPolicyBundleTests: XCTestCase {
    private func makeViewModel() -> AppViewModel {
        let suite = "AppViewModelSafetyPolicyBundleTests.\(UUID().uuidString)"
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
        let storeURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("safety-bundle-queue-\(UUID().uuidString).sqlite3")
        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            historyStore: DownloadHistoryStore(
                maxItems: 50,
                fileURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("safety-bundle-history-\(UUID().uuidString).json")
            ),
            jobStore: try! DownloadJobStore(databaseURL: storeURL)
        )
    }

    func testExportAndImportSafetyPolicyBundleRoundTrip() {
        let viewModel = makeViewModel()
        viewModel.settingsStore.model.safetyMode = .strictAllowlistOnly
        var policy = viewModel.settingsStore.model.safetyPolicy
        policy.allowlistDomains = ["youtube.com"]
        policy.denylistDomains = ["example.com"]
        policy.keywordFilters = ["adult"]
        viewModel.settingsStore.model.safetyPolicy = policy

        let bundleURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("safety-policy-\(UUID().uuidString).json")
        XCTAssertTrue(viewModel.exportSafetyPolicyBundle(to: bundleURL))

        viewModel.settingsStore.model.safetyMode = .balanced
        var cleared = viewModel.settingsStore.model.safetyPolicy
        cleared.allowlistDomains = []
        cleared.denylistDomains = []
        cleared.keywordFilters = []
        viewModel.settingsStore.model.safetyPolicy = cleared

        XCTAssertTrue(viewModel.importSafetyPolicyBundle(from: bundleURL))
        XCTAssertEqual(viewModel.settingsStore.model.safetyMode, .strictAllowlistOnly)
        XCTAssertEqual(viewModel.settingsStore.model.safetyPolicy.allowlistDomains, ["youtube.com"])
        XCTAssertEqual(viewModel.settingsStore.model.safetyPolicy.denylistDomains, ["example.com"])
        XCTAssertEqual(viewModel.settingsStore.model.safetyPolicy.keywordFilters, ["adult"])
    }
}
