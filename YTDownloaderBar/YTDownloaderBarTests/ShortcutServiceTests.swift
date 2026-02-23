import AppKit
import XCTest
@testable import YT_Downloader

final class ShortcutServiceTests: XCTestCase {
    private func makeKeyDownEvent(
        characters: String,
        modifiers: NSEvent.ModifierFlags,
        timestamp: TimeInterval,
        keyCode: UInt16
    ) -> NSEvent {
        guard let event = NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
            timestamp: timestamp,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters.lowercased(),
            isARepeat: false,
            keyCode: keyCode
        ) else {
            fatalError("Failed to synthesize keyDown event")
        }
        return event
    }

    func testDefaultShortcutValuesAreStable() {
        let service = ShortcutService()
        XCTAssertEqual(service.defaultShortcut(for: .openMenu), "⌥⌘Y")
        XCTAssertEqual(service.defaultShortcut(for: .pasteTrimmed), "⌥⌘T")
    }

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

    func testValidateConfiguredShortcutsAllowsClearedState() {
        let service = ShortcutService()
        XCTAssertNil(service.validateConfiguredShortcuts(openMenuShortcut: nil, pasteTrimmedShortcut: nil))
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

    func testAssignShortcutRejectsEmptyShortcut() {
        let service = ShortcutService()
        let assigned = service.assignShortcut(
            target: .openMenu,
            shortcut: "   ",
            openMenuShortcut: nil,
            pasteTrimmedShortcut: nil
        )
        XCTAssertNil(assigned)
        XCTAssertEqual(service.validationMessage, "Shortcut cannot be empty.")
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

    func testShortcutStringFromEventRequiresModifiers() {
        XCTAssertNil(ShortcutService.shortcutString(from: makeKeyDownEvent(characters: "y", modifiers: [], timestamp: 1, keyCode: 16)))
        XCTAssertEqual(
            ShortcutService.shortcutString(from: makeKeyDownEvent(characters: "y", modifiers: [.option, .command], timestamp: 1, keyCode: 16)),
            "⌥⌘Y"
        )
    }

    func testBeginRecordingSetsAndClearsState() {
        let service = ShortcutService()
        service.beginRecording(
            target: .openMenu,
            openMenuShortcut: "⌥⌘Y",
            pasteTrimmedShortcut: "⌥⌘T",
            onCapture: { _ in },
            onCancel: nil
        )
        XCTAssertTrue(service.isRecording)
        switch service.recordingTarget {
        case .openMenu?:
            break
        default:
            XCTFail("Expected openMenu target while recording")
        }
        service.stopRecording()
        XCTAssertFalse(service.isRecording)
        XCTAssertNil(service.recordingTarget)
    }

    func testHandleHotKeyRoutesToConfiguredHandlers() {
        let service = ShortcutService()
        let openExpectation = expectation(description: "open")
        let pasteExpectation = expectation(description: "paste")
        var openCount = 0
        var pasteCount = 0

        service.configureGlobalShortcuts(
            openMenuShortcut: "⌥⌘Y",
            pasteTrimmedShortcut: "⌥⌘T",
            onOpenMenu: {
                openCount += 1
                openExpectation.fulfill()
            },
            onPasteTrimmed: {
                pasteCount += 1
                pasteExpectation.fulfill()
            }
        )

        service.testHandleHotKeyEvent(makeKeyDownEvent(characters: "y", modifiers: [.option, .command], timestamp: 1, keyCode: 16))
        service.testHandleHotKeyEvent(makeKeyDownEvent(characters: "t", modifiers: [.option, .command], timestamp: 2, keyCode: 17))

        wait(for: [openExpectation, pasteExpectation], timeout: 1.0)
        XCTAssertEqual(openCount, 1)
        XCTAssertEqual(pasteCount, 1)
    }

    func testTriggerShortcutDebouncesRapidDuplicates() {
        let service = ShortcutService()
        let expectation = expectation(description: "debounced")
        expectation.expectedFulfillmentCount = 2
        var triggerCount = 0

        let action = {
            triggerCount += 1
            expectation.fulfill()
        }

        service.testTriggerShortcut("⌥⌘Y", timestamp: 10.0, action: action)
        service.testTriggerShortcut("⌥⌘Y", timestamp: 10.05, action: action)
        service.testTriggerShortcut("⌥⌘Y", timestamp: 10.25, action: action)

        wait(for: [expectation], timeout: 1.0)
        XCTAssertEqual(triggerCount, 2)
    }
}
