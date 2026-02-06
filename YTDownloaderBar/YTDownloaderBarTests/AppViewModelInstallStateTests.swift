import XCTest
@testable import YT_Downloader

final class AppViewModelInstallStateTests: XCTestCase {
    func testInstallCompletionStateReturnsIdleWhenNothingMissing() {
        XCTAssertEqual(AppViewModel.installCompletionState(missingTools: []), .idle)
    }

    func testInstallCompletionStateReturnsPartialWhenAnyMissing() {
        XCTAssertEqual(
            AppViewModel.installCompletionState(missingTools: ["ffmpeg"]),
            .partial(["ffmpeg"])
        )
    }
}
