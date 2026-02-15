import XCTest
@testable import YT_Downloader

final class ClipboardDedupeStateTests: XCTestCase {
    func testSkipsRepeatedHashInsideWindow() {
        var state = ClipboardDedupeState()
        let now = Date(timeIntervalSince1970: 1_000)

        XCTAssertFalse(state.shouldSkip(hash: "abc", now: now, window: 20))
        XCTAssertTrue(state.shouldSkip(hash: "abc", now: now.addingTimeInterval(5), window: 20))
    }

    func testAllowsRepeatedHashAfterWindowExpires() {
        var state = ClipboardDedupeState()
        let now = Date(timeIntervalSince1970: 1_000)

        XCTAssertFalse(state.shouldSkip(hash: "abc", now: now, window: 10))
        XCTAssertFalse(state.shouldSkip(hash: "abc", now: now.addingTimeInterval(11), window: 10))
    }

    func testResetClearsPreviousObservation() {
        var state = ClipboardDedupeState()
        let now = Date(timeIntervalSince1970: 1_000)

        XCTAssertFalse(state.shouldSkip(hash: "abc", now: now, window: 30))
        state.reset()
        XCTAssertFalse(state.shouldSkip(hash: "abc", now: now.addingTimeInterval(1), window: 30))
    }
}
