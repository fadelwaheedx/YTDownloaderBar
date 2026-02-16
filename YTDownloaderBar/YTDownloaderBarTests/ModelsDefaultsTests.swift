import XCTest
@testable import YT_Downloader

final class ModelsDefaultsTests: XCTestCase {
    func testClipboardMonitorDefaultIsDisabled() {
        XCTAssertFalse(ClipboardMonitorSettings.default.enabled)
        XCTAssertFalse(SettingsModel.default().clipboardMonitor.enabled)
    }
}
