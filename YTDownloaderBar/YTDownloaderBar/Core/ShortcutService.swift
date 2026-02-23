import AppKit
import Foundation

enum ShortcutTarget {
    case openMenu
    case pasteTrimmed
}

final class ShortcutService: ObservableObject {
    @Published private(set) var isRecording = false
    @Published private(set) var recordingTarget: ShortcutTarget?
    @Published var validationMessage: String?

    private var recordingMonitor: Any?
    private var localHotKeyMonitor: Any?
    private var globalHotKeyMonitor: Any?
    private var openMenuShortcut: String?
    private var pasteTrimmedShortcut: String?
    private var openMenuHandler: (() -> Void)?
    private var pasteTrimmedHandler: (() -> Void)?
    private var lastTriggered: (shortcut: String, timestamp: TimeInterval)?
    private let duplicateTriggerWindow: TimeInterval = 0.15
    private let reservedShortcuts: Set<String> = [
        "⌘Q",
        "⌘W",
        "⌘M",
        "⌘H",
        "⌘TAB",
        "⌘`"
    ]

    func beginRecording(
        target: ShortcutTarget,
        openMenuShortcut: String?,
        pasteTrimmedShortcut: String?,
        onCapture: @escaping (String) -> Void,
        onCancel: (() -> Void)? = nil
    ) {
        stopRecording()
        isRecording = true
        recordingTarget = target

        recordingMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            if event.keyCode == 53 { // Escape
                self.validationMessage = nil
                self.stopRecording()
                onCancel?()
                return nil
            }

            guard let shortcut = Self.shortcutString(from: event) else {
                self.validationMessage = "Press a modifier key combination, for example Option+Command+Y."
                return nil
            }

            let other = target == .openMenu ? pasteTrimmedShortcut : openMenuShortcut
            if let error = self.validate(shortcut: shortcut, otherShortcut: other) {
                self.validationMessage = error
                return nil
            }

            self.validationMessage = nil
            self.stopRecording()
            onCapture(shortcut)
            self.configureGlobalShortcuts(
                openMenuShortcut: target == .openMenu ? shortcut : openMenuShortcut,
                pasteTrimmedShortcut: target == .pasteTrimmed ? shortcut : pasteTrimmedShortcut,
                onOpenMenu: self.openMenuHandler,
                onPasteTrimmed: self.pasteTrimmedHandler
            )
            return nil
        }
    }

    func stopRecording() {
        if let recordingMonitor {
            NSEvent.removeMonitor(recordingMonitor)
        }
        recordingMonitor = nil
        isRecording = false
        recordingTarget = nil
    }

    func configureGlobalShortcuts(
        openMenuShortcut: String?,
        pasteTrimmedShortcut: String?,
        onOpenMenu: (() -> Void)?,
        onPasteTrimmed: (() -> Void)?
    ) {
        self.openMenuShortcut = normalizedShortcut(openMenuShortcut)
        self.pasteTrimmedShortcut = normalizedShortcut(pasteTrimmedShortcut)
        self.openMenuHandler = onOpenMenu
        self.pasteTrimmedHandler = onPasteTrimmed
        rebuildHotKeyMonitors()
    }

    func clearGlobalShortcuts() {
        openMenuShortcut = nil
        pasteTrimmedShortcut = nil
        openMenuHandler = nil
        pasteTrimmedHandler = nil
        removeHotKeyMonitors()
    }

    func defaultShortcut(for target: ShortcutTarget) -> String {
        switch target {
        case .openMenu:
            return "⌥⌘Y"
        case .pasteTrimmed:
            return "⌥⌘T"
        }
    }

    @discardableResult
    func assignShortcut(
        target: ShortcutTarget,
        shortcut: String,
        openMenuShortcut: String?,
        pasteTrimmedShortcut: String?
    ) -> (openMenu: String?, pasteTrimmed: String?)? {
        guard let normalized = normalizedShortcut(shortcut) else {
            validationMessage = "Shortcut cannot be empty."
            return nil
        }
        let normalizedOpen = normalizedShortcut(openMenuShortcut)
        let normalizedPaste = normalizedShortcut(pasteTrimmedShortcut)
        let other = target == .openMenu ? normalizedPaste : normalizedOpen
        if let error = validate(shortcut: normalized, otherShortcut: other) {
            validationMessage = error
            return nil
        }
        validationMessage = nil
        switch target {
        case .openMenu:
            return (openMenu: normalized, pasteTrimmed: normalizedPaste)
        case .pasteTrimmed:
            return (openMenu: normalizedOpen, pasteTrimmed: normalized)
        }
    }

    func validateConfiguredShortcuts(openMenuShortcut: String?, pasteTrimmedShortcut: String?) -> String? {
        let normalizedOpen = normalizedShortcut(openMenuShortcut)
        let normalizedPaste = normalizedShortcut(pasteTrimmedShortcut)
        if let normalizedOpen, let error = validate(shortcut: normalizedOpen, otherShortcut: normalizedPaste) {
            return "Open menu shortcut: \(error)"
        }
        if let normalizedPaste, let error = validate(shortcut: normalizedPaste, otherShortcut: normalizedOpen) {
            return "Paste-trimmed shortcut: \(error)"
        }
        return nil
    }

    func validate(shortcut: String, otherShortcut: String?) -> String? {
        guard let normalized = normalizedShortcut(shortcut) else {
            return "Shortcut cannot be empty."
        }
        if normalized == normalizedShortcut(otherShortcut) {
            return "This shortcut is already assigned to another action."
        }
        if reservedShortcuts.contains(normalized) {
            return "This shortcut is reserved by macOS. Choose a different combination."
        }
        return nil
    }

    static func shortcutString(from event: NSEvent) -> String? {
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
        if modifiers.isEmpty { return nil }

        guard let chars = event.charactersIgnoringModifiers?.uppercased(), !chars.isEmpty else {
            return nil
        }

        var value = ""
        if modifiers.contains(.control) { value += "⌃" }
        if modifiers.contains(.option) { value += "⌥" }
        if modifiers.contains(.shift) { value += "⇧" }
        if modifiers.contains(.command) { value += "⌘" }
        value += chars
        return value
    }

    deinit {
        stopRecording()
        removeHotKeyMonitors()
    }

    private func normalizedShortcut(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed.uppercased()
    }

    private func rebuildHotKeyMonitors() {
        removeHotKeyMonitors()
        let hasAnyHotKey = openMenuShortcut != nil || pasteTrimmedShortcut != nil
        guard hasAnyHotKey else { return }

        localHotKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleHotKey(event)
            return event
        }
        globalHotKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleHotKey(event)
        }
    }

    private func removeHotKeyMonitors() {
        if let localHotKeyMonitor {
            NSEvent.removeMonitor(localHotKeyMonitor)
        }
        if let globalHotKeyMonitor {
            NSEvent.removeMonitor(globalHotKeyMonitor)
        }
        localHotKeyMonitor = nil
        globalHotKeyMonitor = nil
    }

    private func handleHotKey(_ event: NSEvent) {
        guard !isRecording else { return }
        guard let shortcut = Self.shortcutString(from: event)?.uppercased() else { return }

        if shortcut == openMenuShortcut {
            triggerShortcut(shortcut: shortcut, timestamp: event.timestamp, action: openMenuHandler)
        } else if shortcut == pasteTrimmedShortcut {
            triggerShortcut(shortcut: shortcut, timestamp: event.timestamp, action: pasteTrimmedHandler)
        }
    }

    private func triggerShortcut(shortcut: String, timestamp: TimeInterval, action: (() -> Void)?) {
        guard let action else { return }
        if let lastTriggered, lastTriggered.shortcut == shortcut, abs(timestamp - lastTriggered.timestamp) < duplicateTriggerWindow {
            return
        }
        lastTriggered = (shortcut, timestamp)
        DispatchQueue.main.async(execute: action)
    }
}

#if DEBUG
extension ShortcutService {
    // Test-only shim to drive private shortcut routing without NSEvent monitor registration.
    func testHandleHotKeyEvent(_ event: NSEvent) {
        handleHotKey(event)
    }

    // Test-only shim to exercise duplicate-window behavior deterministically.
    func testTriggerShortcut(_ shortcut: String, timestamp: TimeInterval, action: (() -> Void)?) {
        triggerShortcut(shortcut: shortcut, timestamp: timestamp, action: action)
    }
}
#endif
