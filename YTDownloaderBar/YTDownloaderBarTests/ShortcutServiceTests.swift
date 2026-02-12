import XCTest
@testable import YT_Downloader

final class ShortcutServiceTests: XCTestCase {
    func testValidateRejectsDuplicateShortcut() {
        let service = ShortcutService()
        let result = service.validate(shortcut: "⌥⌘Y", otherShortcut: "⌥⌘Y")
        XCTAssertEqual(result, "This shortcut is already assigned to another action.")
    }

    func testValidateRejectsDuplicateShortcutCaseInsensitive() {
        let service = ShortcutService()
        let result = service.validate(shortcut: "⌥⌘y", otherShortcut: "⌥⌘Y")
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

    func testValidateConfiguredShortcutsReportsConflict() {
        let service = ShortcutService()
        let result = service.validateConfiguredShortcuts(openMenuShortcut: "⌥⌘Y", pasteTrimmedShortcut: "⌥⌘Y")
        XCTAssertEqual(result, "Open menu shortcut: This shortcut is already assigned to another action.")
    }

    func testAssignShortcutNormalizesAndReturnsUpdatedPair() {
        let service = ShortcutService()
        let assigned = service.assignShortcut(
            target: .openMenu,
            shortcut: "⌥⌘y",
            openMenuShortcut: nil,
            pasteTrimmedShortcut: "⌥⌘T"
        )
        XCTAssertEqual(assigned?.openMenu, "⌥⌘Y")
        XCTAssertEqual(assigned?.pasteTrimmed, "⌥⌘T")
        XCTAssertNil(service.validationMessage)
    }

    func testAssignShortcutRejectsReservedCombination() {
        let service = ShortcutService()
        let assigned = service.assignShortcut(
            target: .pasteTrimmed,
            shortcut: "⌘H",
            openMenuShortcut: "⌥⌘Y",
            pasteTrimmedShortcut: nil
        )
        XCTAssertNil(assigned)
        XCTAssertEqual(service.validationMessage, "This shortcut is reserved by macOS. Choose a different combination.")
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
