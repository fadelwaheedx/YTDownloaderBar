import XCTest
@testable import YT_Downloader

@MainActor
final class AppViewModelQueuePlanningTests: XCTestCase {
    private func makeIsolatedJobStore() -> DownloadJobStore {
        let dbURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-planning-vm-\(UUID().uuidString).sqlite3")
        return try! DownloadJobStore(databaseURL: dbURL)
    }

    private func makeViewModel(
        now: @escaping () -> Date,
        queuePlanningStore: QueuePlanningStore
    ) -> AppViewModel {
        let suite = "AppViewModelQueuePlanningTests.\(UUID().uuidString)"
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
        return AppViewModel(
            settingsStore: settings,
            toolLocator: locator,
            startupService: startup,
            queuePlanningStore: queuePlanningStore,
            historyStore: DownloadHistoryStore(
                maxItems: 50,
                fileURL: FileManager.default.temporaryDirectory
                    .appendingPathComponent("queue-planning-history-\(UUID().uuidString).json")
            ),
            jobStore: makeIsolatedJobStore(),
            nowProvider: now
        )
    }

    func testApplyQueueTemplateMutatesTransferSettings() {
        let store = QueuePlanningStore(
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("queue-planning-store-\(UUID().uuidString).json")
        )
        let viewModel = makeViewModel(now: Date.init, queuePlanningStore: store)
        XCTAssertTrue(viewModel.upsertQueueTemplate(
            name: "Throughput",
            maxConcurrentDownloads: 4,
            connectionsCount: 12,
            bandwidthLimitKBps: 1500,
            rememberOnResume: true
        ))
        guard let templateID = viewModel.queueTemplates.first?.id else {
            return XCTFail("Expected template")
        }

        XCTAssertTrue(viewModel.applyQueueTemplate(id: templateID))
        XCTAssertEqual(viewModel.settingsStore.model.concurrentDownloads, 4)
        XCTAssertEqual(viewModel.settingsStore.model.connectionsCount, 8)
        XCTAssertEqual(viewModel.settingsStore.model.bandwidthLimitKBps, 1500)
        XCTAssertTrue(viewModel.settingsStore.model.rememberOnResume)
    }

    func testAutoStartDefersWhenOutsideConfiguredScheduleWindow() {
        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let store = QueuePlanningStore(
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("queue-planning-store-\(UUID().uuidString).json")
        )
        let viewModel = makeViewModel(now: { fixedNow }, queuePlanningStore: store)
        viewModel.updateQueueSchedulePolicy(
            enabled: true,
            startHour: 22,
            endHour: 23,
            allowedWeekdaysCSV: "1,2,3,4,5,6,7",
            selectedTemplateID: nil
        )

        viewModel.startDownload(urls: ["https://example.com/video"])

        XCTAssertEqual(viewModel.queueReadyCount, 1)
        XCTAssertTrue(viewModel.isQueuePaused)
        XCTAssertFalse(viewModel.isQueueRunning)
        XCTAssertNotNil(viewModel.queueSchedulingStatusMessage)
    }
}
