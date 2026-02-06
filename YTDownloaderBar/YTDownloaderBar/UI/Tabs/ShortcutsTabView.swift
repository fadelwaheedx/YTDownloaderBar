import SwiftUI

struct ShortcutsTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Keyboard Shortcuts", subtitle: "Global triggers") {
            Toggle("Enable global menu shortcut", isOn: Binding(
                get: { (settings.keyboardShortcutOpenMenu.wrappedValue ?? "").isEmpty == false },
                set: { settings.keyboardShortcutOpenMenu.wrappedValue = $0 ? "⌥⌘Y" : nil }
            ))
            if (settings.keyboardShortcutOpenMenu.wrappedValue ?? "").isEmpty == false {
                TextField("Open menu shortcut", text: Binding(
                    get: { settings.keyboardShortcutOpenMenu.wrappedValue ?? "⌥⌘Y" },
                    set: { settings.keyboardShortcutOpenMenu.wrappedValue = $0 }
                ))
            }

            Toggle("Enable global paste-trimmed shortcut", isOn: Binding(
                get: { (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false },
                set: { settings.keyboardShortcutPasteTrimmed.wrappedValue = $0 ? "⌥⌘T" : nil }
            ))
            if (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false {
                TextField("Paste-trimmed shortcut", text: Binding(
                    get: { settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "⌥⌘T" },
                    set: { settings.keyboardShortcutPasteTrimmed.wrappedValue = $0 }
                ))
            }

            DSHelperText(text: "Shortcut recording is planned. For now, enter a symbolic key combo manually.")
        }
    }
}
