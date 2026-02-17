import XCTest
@testable import YT_Downloader

final class ModelsDefaultsTests: XCTestCase {
    func testClipboardMonitorDefaultIsEnabled() {
        XCTAssertTrue(ClipboardMonitorSettings.default.enabled)
        XCTAssertTrue(SettingsModel.default().clipboardMonitor.enabled)
    }
}
