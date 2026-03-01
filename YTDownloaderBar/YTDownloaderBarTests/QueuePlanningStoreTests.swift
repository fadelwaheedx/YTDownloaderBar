import XCTest
@testable import YT_Downloader

final class QueuePlanningStoreTests: XCTestCase {
    private func makeStore() -> QueuePlanningStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("queue-planning-\(UUID().uuidString).json")
        return QueuePlanningStore(fileURL: url)
    }

    func testSaveAndLoadQueuePlanningState() {
        let store = makeStore()
        let template = QueueTemplate(
            name: "Night Queue",
            maxConcurrentDownloads: 4,
            connectionsCount: 12,
            bandwidthLimitKBps: 2_000,
            rememberOnResume: true
        )
        let state = QueuePlanningState(
            templates: [template],
            schedulePolicy: QueueSchedulePolicy(
                enabled: true,
                startHour: 22,
                endHour: 6,
                allowedWeekdays: [2, 3, 4, 5, 6],
                selectedTemplateID: template.id
            )
        )

        XCTAssertTrue(store.save(state))
        let loaded = store.load()

        XCTAssertEqual(loaded.templates.count, 1)
        XCTAssertEqual(loaded.templates.first?.name, "Night Queue")
        XCTAssertEqual(loaded.templates.first?.connectionsCount, 8)
        XCTAssertEqual(loaded.schedulePolicy.startHour, 22)
        XCTAssertEqual(loaded.schedulePolicy.endHour, 6)
        XCTAssertEqual(loaded.schedulePolicy.selectedTemplateID, template.id)
    }

    func testSchedulePolicyHandlesOvernightAndWeekdayWindows() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let policy = QueueSchedulePolicy(
            enabled: true,
            startHour: 22,
            endHour: 6,
            allowedWeekdays: [2, 3, 4, 5, 6],
            selectedTemplateID: nil
        )
        let weekdayLate = calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 2, hour: 23, minute: 0 // Monday
        ))!
        let weekdayMorning = calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 3, hour: 5, minute: 0 // Tuesday
        ))!
        let weekendDate = calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 1, hour: 23, minute: 0 // Sunday
        ))!

        XCTAssertTrue(policy.isActive(at: weekdayLate, calendar: calendar))
        XCTAssertTrue(policy.isActive(at: weekdayMorning, calendar: calendar))
        XCTAssertFalse(policy.isActive(at: weekendDate, calendar: calendar))
    }
}
