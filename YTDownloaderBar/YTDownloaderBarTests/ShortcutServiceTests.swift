import XCTest
@testable import YT_Downloader

final class ShortcutServiceTests: XCTestCase {
    func testValidateRejectsDuplicateShortcut() {
        let service = ShortcutService()
        let result = service.validate(shortcut: "⌥⌘Y", otherShortcut: "⌥⌘Y")
        XCTAssertEqual(result, "This shortcut is already assigned to another action.")
    }

    func testValidateRejectsReservedShortcut() {
        let service = ShortcutService()
        let result = service.validate(shortcut: "⌘Q", otherShortcut: nil)
        XCTAssertEqual(result, "This shortcut is reserved by macOS. Choose a different combination.")
    }

    func testValidateAcceptsUniqueShortcut() {
        let service = ShortcutService()
        let result = service.validate(shortcut: "⌥⌘Y", otherShortcut: "⌥⌘T")
        XCTAssertNil(result)
    }

    func testConfigureAndClearGlobalShortcuts() {
        let service = ShortcutService()
        service.configureGlobalShortcuts(
            openMenuShortcut: "⌥⌘Y",
            pasteTrimmedShortcut: "⌥⌘T",
            onOpenMenu: {},
            onPasteTrimmed: {}
        )
        service.clearGlobalShortcuts()
        XCTAssertFalse(service.isRecording)
    }
}
