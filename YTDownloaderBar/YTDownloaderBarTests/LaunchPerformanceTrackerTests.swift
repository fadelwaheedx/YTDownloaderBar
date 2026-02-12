import XCTest
@testable import YT_Downloader

final class LaunchPerformanceTrackerTests: XCTestCase {
    func testSnapshotIsPendingBeforeMarkReady() {
        let tracker = LaunchPerformanceTracker(processStartUptime: 100, targetMilliseconds: 400)
        let snapshot = tracker.snapshot()

        XCTAssertNil(snapshot.measuredMilliseconds)
        XCTAssertNil(snapshot.isWithinTarget)
        XCTAssertTrue(snapshot.summary.contains("pending"))
    }

    func testSnapshotComputesMillisecondsAndRespectsThreshold() {
        let tracker = LaunchPerformanceTracker(processStartUptime: 100, targetMilliseconds: 400)
        tracker.markStatusBarReady(nowUptime: 100.25)
        let snapshot = tracker.snapshot()

        XCTAssertNotNil(snapshot.measuredMilliseconds)
        XCTAssertEqual(snapshot.isWithinTarget, true)
        XCTAssertTrue(snapshot.summary.contains("within target"))
    }

    func testFirstMarkWinsForColdLaunchMetric() {
        let tracker = LaunchPerformanceTracker(processStartUptime: 100, targetMilliseconds: 400)
        tracker.markStatusBarReady(nowUptime: 100.7)
        tracker.markStatusBarReady(nowUptime: 101.3)

        let snapshot = tracker.snapshot()
        XCTAssertEqual(snapshot.measuredMilliseconds ?? -1, 700, accuracy: 0.1)
        XCTAssertEqual(snapshot.isWithinTarget, false)
    }
}
