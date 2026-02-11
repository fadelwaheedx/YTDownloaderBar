import SwiftUI

struct ShortcutsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @ObservedObject private var shortcutService: ShortcutService

    init(viewModel: AppViewModel) {
        self.viewModel = viewModel
        _shortcutService = ObservedObject(wrappedValue: viewModel.shortcutService)
    }

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Keyboard Shortcuts", subtitle: "Global triggers") {
            Toggle("Enable global menu shortcut", isOn: Binding(
                get: { (settings.keyboardShortcutOpenMenu.wrappedValue ?? "").isEmpty == false },
                set: { settings.keyboardShortcutOpenMenu.wrappedValue = $0 ? "⌥⌘Y" : nil }
            ))
            if (settings.keyboardShortcutOpenMenu.wrappedValue ?? "").isEmpty == false {
                HStack {
                    TextField("Open menu shortcut", text: Binding(
                        get: { settings.keyboardShortcutOpenMenu.wrappedValue ?? "⌥⌘Y" },
                        set: { settings.keyboardShortcutOpenMenu.wrappedValue = $0 }
                    ))
                    Button(shortcutService.isRecording && shortcutService.recordingTarget == .openMenu ? "Recording..." : "Record Shortcut") {
                        shortcutService.beginRecording(
                            target: .openMenu,
                            openMenuShortcut: settings.keyboardShortcutOpenMenu.wrappedValue,
                            pasteTrimmedShortcut: settings.keyboardShortcutPasteTrimmed.wrappedValue
                        ) { captured in
                            settings.keyboardShortcutOpenMenu.wrappedValue = captured
                        }
                    }
                }
            }

            Toggle("Enable global paste-trimmed shortcut", isOn: Binding(
                get: { (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false },
                set: { settings.keyboardShortcutPasteTrimmed.wrappedValue = $0 ? "⌥⌘T" : nil }
            ))
            if (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false {
                HStack {
                    TextField("Paste-trimmed shortcut", text: Binding(
                        get: { settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "⌥⌘T" },
                        set: { settings.keyboardShortcutPasteTrimmed.wrappedValue = $0 }
                    ))
                    Button(shortcutService.isRecording && shortcutService.recordingTarget == .pasteTrimmed ? "Recording..." : "Record Shortcut") {
                        shortcutService.beginRecording(
                            target: .pasteTrimmed,
                            openMenuShortcut: settings.keyboardShortcutOpenMenu.wrappedValue,
                            pasteTrimmedShortcut: settings.keyboardShortcutPasteTrimmed.wrappedValue
                        ) { captured in
                            settings.keyboardShortcutPasteTrimmed.wrappedValue = captured
                        }
                    }
                }
            }

            if let message = shortcutService.validationMessage, !message.isEmpty {
                Text(message)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.warning)
            }
            DSHelperText(text: "Use Record Shortcut to capture a key combo. Press Escape to cancel recording.")
        }
    }
}
