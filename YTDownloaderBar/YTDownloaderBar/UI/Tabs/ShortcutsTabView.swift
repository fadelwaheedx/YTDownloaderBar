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
                set: { enabled in
                    settings.keyboardShortcutOpenMenu.wrappedValue = enabled
                        ? (settings.keyboardShortcutOpenMenu.wrappedValue ?? shortcutService.defaultShortcut(for: .openMenu))
                        : nil
                    refreshValidation(using: settings)
                }
            ))
            .accessibilityIdentifier("shortcuts-enable-openmenu-toggle")
            if (settings.keyboardShortcutOpenMenu.wrappedValue ?? "").isEmpty == false {
                HStack {
                    Text(settings.keyboardShortcutOpenMenu.wrappedValue ?? shortcutService.defaultShortcut(for: .openMenu))
                        .font(DS.Typography.mono)
                        .accessibilityIdentifier("shortcuts-openmenu-value")
                    Spacer()
                    Button(shortcutService.isRecording && shortcutService.recordingTarget == .openMenu ? "Recording..." : "Record Shortcut") {
                        beginRecording(target: .openMenu, settings: settings)
                    }
                    .accessibilityIdentifier("shortcuts-openmenu-record")
                    Button("Clear") {
                        if shortcutService.recordingTarget == .openMenu {
                            shortcutService.stopRecording()
                        }
                        settings.keyboardShortcutOpenMenu.wrappedValue = nil
                        refreshValidation(using: settings)
                    }
                    .accessibilityIdentifier("shortcuts-openmenu-clear")
                }
            }

            Toggle("Enable global paste-trimmed shortcut", isOn: Binding(
                get: { (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false },
                set: { enabled in
                    settings.keyboardShortcutPasteTrimmed.wrappedValue = enabled
                        ? (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? shortcutService.defaultShortcut(for: .pasteTrimmed))
                        : nil
                    refreshValidation(using: settings)
                }
            ))
            .accessibilityIdentifier("shortcuts-enable-pastetrimmed-toggle")
            if (settings.keyboardShortcutPasteTrimmed.wrappedValue ?? "").isEmpty == false {
                HStack {
                    Text(settings.keyboardShortcutPasteTrimmed.wrappedValue ?? shortcutService.defaultShortcut(for: .pasteTrimmed))
                        .font(DS.Typography.mono)
                        .accessibilityIdentifier("shortcuts-pastetrimmed-value")
                    Spacer()
                    Button(shortcutService.isRecording && shortcutService.recordingTarget == .pasteTrimmed ? "Recording..." : "Record Shortcut") {
                        beginRecording(target: .pasteTrimmed, settings: settings)
                    }
                    .accessibilityIdentifier("shortcuts-pastetrimmed-record")
                    Button("Clear") {
                        if shortcutService.recordingTarget == .pasteTrimmed {
                            shortcutService.stopRecording()
                        }
                        settings.keyboardShortcutPasteTrimmed.wrappedValue = nil
                        refreshValidation(using: settings)
                    }
                    .accessibilityIdentifier("shortcuts-pastetrimmed-clear")
                }
            }

            if shortcutService.isRecording {
                HStack {
                    Text(recordingPrompt)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                    Spacer()
                    Button("Cancel Recording") {
                        shortcutService.stopRecording()
                        refreshValidation(using: settings)
                    }
                    .accessibilityIdentifier("shortcuts-cancel-recording")
                }
            }

            if let message = shortcutService.validationMessage, !message.isEmpty {
                Text(message)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.warning)
                    .accessibilityIdentifier("shortcuts-validation-message")
            }
            DSHelperText(text: "Use Record Shortcut to capture a key combo. Press Escape to cancel recording.")
        }
        .onAppear {
            refreshValidation(using: settings)
        }
        .onChange(of: settings.keyboardShortcutOpenMenu.wrappedValue) { _, _ in
            refreshValidation(using: settings)
        }
        .onChange(of: settings.keyboardShortcutPasteTrimmed.wrappedValue) { _, _ in
            refreshValidation(using: settings)
        }
    }

    private var recordingPrompt: String {
        switch shortcutService.recordingTarget {
        case .openMenu:
            return "Recording open-menu shortcut. Press a key combo now."
        case .pasteTrimmed:
            return "Recording paste-trimmed shortcut. Press a key combo now."
        case .none:
            return "Recording shortcut. Press a key combo now."
        }
    }

    private func beginRecording(target: ShortcutTarget, settings: Binding<SettingsModel>) {
        shortcutService.beginRecording(
            target: target,
            openMenuShortcut: settings.keyboardShortcutOpenMenu.wrappedValue,
            pasteTrimmedShortcut: settings.keyboardShortcutPasteTrimmed.wrappedValue
        ) { captured in
            guard let assigned = shortcutService.assignShortcut(
                target: target,
                shortcut: captured,
                openMenuShortcut: settings.keyboardShortcutOpenMenu.wrappedValue,
                pasteTrimmedShortcut: settings.keyboardShortcutPasteTrimmed.wrappedValue
            ) else {
                return
            }
            settings.keyboardShortcutOpenMenu.wrappedValue = assigned.openMenu
            settings.keyboardShortcutPasteTrimmed.wrappedValue = assigned.pasteTrimmed
            refreshValidation(using: settings)
        } onCancel: {
            refreshValidation(using: settings)
        }
    }

    private func refreshValidation(using settings: Binding<SettingsModel>) {
        shortcutService.validationMessage = shortcutService.validateConfiguredShortcuts(
            openMenuShortcut: settings.keyboardShortcutOpenMenu.wrappedValue,
            pasteTrimmedShortcut: settings.keyboardShortcutPasteTrimmed.wrappedValue
        )
    }
}
