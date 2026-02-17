import SwiftUI
import AppKit

struct GeneralTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "General", subtitle: "App behavior and defaults") {
            Toggle("Start at login", isOn: Binding(
                get: { settings.startAtLogin.wrappedValue },
                set: { _ = viewModel.updateStartAtLogin($0) }
            ))
            DSHelperText(text: "Automatically launch the app when you sign in.")

            Toggle("Hide personal information", isOn: settings.hidePersonalInformation)
            DSHelperText(text: "Obscure personal fields in menu and status views.")

            Toggle("Clipboard monitoring", isOn: Binding(
                get: { settings.clipboardMonitor.wrappedValue.enabled },
                set: {
                    var next = settings.clipboardMonitor.wrappedValue
                    next.enabled = $0
                    settings.clipboardMonitor.wrappedValue = next
                }
            ))
            DSHelperText(text: "Automatically detect copied URLs. This can be toggled from the menu bar at any time.")

            Toggle("Share minimal telemetry (opt-in)", isOn: settings.telemetryOptIn)
            DSHelperText(text: "Stores local-only counters for engine-update failures and diagnostics.")

            Picker("Default start behavior", selection: settings.jobStartPolicy) {
                Text("Auto-start downloads").tag(JobStartPolicy.autoAfterValidation)
                Text("Manual queue start").tag(JobStartPolicy.manual)
            }

            Toggle("Show onboarding on next launch", isOn: Binding(
                get: { !viewModel.settingsStore.didCompleteOnboarding },
                set: { viewModel.settingsStore.didCompleteOnboarding = !$0 }
            ))
            HStack {
                Button("Open Onboarding…") {
                    viewModel.requestOnboarding()
                }
                Button("Reset onboarding") {
                    viewModel.settingsStore.didCompleteOnboarding = false
                }
                Spacer()
                Button("Open Downloads Folder") {
                    let path = viewModel.settingsStore.model.outputFolder
                    NSWorkspace.shared.open(URL(fileURLWithPath: path))
                }
            }

            Divider()

            HStack {
                Text("Download directory")
                Spacer()
                Text(viewModel.settingsStore.model.outputFolder)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .lineLimit(1)
            }
        }
    }
}
