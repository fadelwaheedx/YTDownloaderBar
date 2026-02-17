import XCTest
@testable import YT_Downloader

final class ModelsDefaultsTests: XCTestCase {
    func testClipboardMonitorDefaultIsEnabled() {
        XCTAssertTrue(ClipboardMonitorSettings.default.enabled)
        XCTAssertTrue(SettingsModel.default().clipboardMonitor.enabled)
    }

    func testAppModeAndStartPolicyDefaults() {
        let model = SettingsModel.default()
        XCTAssertEqual(model.appMode, .casual)
        XCTAssertEqual(model.jobStartPolicy, .autoAfterValidation)
        XCTAssertEqual(model.safetyMode, .balanced)
    }
}
