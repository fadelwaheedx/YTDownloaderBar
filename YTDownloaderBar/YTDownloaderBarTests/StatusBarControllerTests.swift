import XCTest
@testable import YT_Downloader

@MainActor
final class StatusBarControllerTests: XCTestCase {
    private func makeIsolatedJobStore(
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("statusbar-store-\(UUID().uuidString).sqlite3")
        do {
            return try DownloadJobStore(databaseURL: dbURL)
        } catch {
            XCTFail("Failed to create isolated job store: \(error)", file: file, line: line)
            return try! DownloadJobStore(
                databaseURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("statusbar-store-fallback-\(UUID().uuidString).sqlite3")
            )
        }
    }

    private func makeViewModel(clipboardMonitoringEnabled: Bool = true) -> AppViewModel {
        let suite = "StatusBarControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)

        let settingsStore = SettingsStore(defaults: defaults)
        var model = settingsStore.model
        model.clipboardMonitor.enabled = clipboardMonitoringEnabled
        settingsStore.model = model

        let recentJobs = RecentJobsStore(
            maxItems: 20,
            fileURL: FileManager.default.temporaryDirectory.appendingPathComponent("recent-jobs-\(UUID().uuidString).json")
        )
        let locator = ToolLocator(
            scanOverride: {
                (
                    ytDlp: URL(fileURLWithPath: "/usr/bin/true"),
                    ffmpeg: URL(fileURLWithPath: "/usr/bin/true"),
                    aria2c: nil
                )
            }
        )
        let startup = StartupService(statusProvider: { false }, setter: { _ in true })

        return AppViewModel(
            settingsStore: settingsStore,
            recentJobs: recentJobs,
            toolLocator: locator,
            startupService: startup,
            enableAutomaticEngineChecks: false,
            jobStore: makeIsolatedJobStore()
        )
    }

    func testClipboardMonitoringMenuTitleTracksSettingsChanges() {
        let viewModel = makeViewModel()
        var controller: StatusBarController? = StatusBarController(viewModel: viewModel)

        XCTAssertEqual(controller?.clipboardMonitoringMenuTitleForTesting, "Clipboard Monitoring: On")

        var model = viewModel.settingsStore.model
        model.clipboardMonitor.enabled = false
        viewModel.settingsStore.model = model
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(controller?.clipboardMonitoringMenuTitleForTesting, "Clipboard Monitoring: Off")

        model.clipboardMonitor.enabled = true
        viewModel.settingsStore.model = model
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertEqual(controller?.clipboardMonitoringMenuTitleForTesting, "Clipboard Monitoring: On")

        controller = nil
    }

    func testClipboardMonitoringMenuTitleDefaultsToOffWhenDisabled() {
        let viewModel = makeViewModel(clipboardMonitoringEnabled: false)
        var controller: StatusBarController? = StatusBarController(viewModel: viewModel)

        XCTAssertEqual(controller?.clipboardMonitoringMenuTitleForTesting, "Clipboard Monitoring: Off")

        controller = nil
    }

    func testUnitTestHostDisablesStatusItemCreation() {
        StatusBarController.forceDisableStatusItemForTesting = true
        defer { StatusBarController.forceDisableStatusItemForTesting = false }
        
        let viewModel = makeViewModel()
        var controller: StatusBarController? = StatusBarController(viewModel: viewModel)

        XCTAssertEqual(controller?.isStatusItemEnabledForTesting, false)
        XCTAssertEqual(controller?.isClipboardMonitoringActiveForTesting, false)

        controller = nil
    }

    func testAccessibilityLabelTracksCurrentGlanceStatus() {
        let viewModel = makeViewModel()
        var controller: StatusBarController? = StatusBarController(viewModel: viewModel)

        XCTAssertTrue(controller?.statusItemAccessibilityLabelForTesting.contains("Idle") == true)

        viewModel.lastErrorCategory = .network
        RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        XCTAssertTrue(controller?.statusItemAccessibilityLabelForTesting.contains("Needs Attention: Network issue") == true)

        controller = nil
    }

    func testOpenPanelAndSettingsMenuItemsUseUniqueActions() {
        let viewModel = makeViewModel()
        var controller: StatusBarController? = StatusBarController(viewModel: viewModel)

        let actions = controller?.menuItemActionByTitleForTesting ?? [:]
        XCTAssertEqual(actions["Open Panel…"], "openPanel")
        XCTAssertEqual(actions["Settings…"], "openSettings")
        XCTAssertNotEqual(actions["Open Panel…"], actions["Settings…"])

        controller = nil
    }

    func testUITestOpenPanelArgumentSkipsOnboardingAndShowsPanel() {
        let viewModel = makeViewModel()
        var controller: StatusBarController? = StatusBarController(
            viewModel: viewModel,
            processArgumentsProvider: { ["--uitest-open-panel"] }
        )

        RunLoop.current.run(until: Date().addingTimeInterval(0.3))

        XCTAssertTrue(viewModel.settingsStore.didCompleteOnboarding)
        XCTAssertEqual(controller?.isPanelWindowVisibleForTesting, true)

        controller = nil
    }
}
