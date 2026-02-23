import SwiftUI

struct GeneralTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "General", subtitle: "App behavior and defaults", icon: "gearshape.fill") {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Toggle("Start at login", isOn: Binding(
                    get: { settings.startAtLogin.wrappedValue },
                    set: { _ = viewModel.updateStartAtLogin($0) }
                ))
                .accessibilityIdentifier("general-start-at-login-toggle")
                DSHelperText(text: "Automatically launch the app when you sign in.")

                Toggle("Hide personal information", isOn: settings.hidePersonalInformation)
                    .accessibilityIdentifier("general-hide-personal-toggle")
                DSHelperText(text: "Obscure personal fields in menu and status views.")

                Toggle("Clipboard monitoring", isOn: Binding(
                    get: { settings.clipboardMonitor.wrappedValue.enabled },
                    set: {
                        var next = settings.clipboardMonitor.wrappedValue
                        next.enabled = $0
                        settings.clipboardMonitor.wrappedValue = next
                    }
                ))
                .accessibilityIdentifier("general-clipboard-monitor-toggle")
                DSHelperText(text: "Automatically detect copied URLs. This can be toggled from the menu bar at any time.")

                Toggle("Share minimal telemetry (opt-in)", isOn: settings.telemetryOptIn)
                    .accessibilityIdentifier("general-telemetry-toggle")
                DSHelperText(text: "Stores local-only counters for engine-update failures and diagnostics.")

                Picker("Default start behavior", selection: settings.jobStartPolicy) {
                    Text("Auto-start downloads").tag(JobStartPolicy.autoAfterValidation)
                    Text("Manual queue start").tag(JobStartPolicy.manual)
                }
                .accessibilityIdentifier("general-start-policy-picker")

                Toggle("Show onboarding on next launch", isOn: Binding(
                    get: { !viewModel.settingsStore.didCompleteOnboarding },
                    set: { viewModel.settingsStore.didCompleteOnboarding = !$0 }
                ))
                .accessibilityIdentifier("general-show-onboarding-toggle")
                
                HStack(spacing: DS.Spacing.md) {
                    DSButton(title: "Open Onboarding…", icon: "hand.wave.fill", style: .secondary) {
                        viewModel.requestOnboarding()
                    }
                    .accessibilityIdentifier("general-open-onboarding")
                    
                    DSButton(title: "Reset", icon: "arrow.counterclockwise", style: .secondary) {
                        viewModel.settingsStore.didCompleteOnboarding = false
                    }
                    .accessibilityIdentifier("general-reset-onboarding")
                    
                    Spacer()
                    
                    DSButton(title: "Open Downloads", icon: "folder.fill", style: .primary) {
                        viewModel.openDownloadsFolder()
                    }
                    .accessibilityIdentifier("general-open-downloads-folder")
                }

                Divider()

                HStack {
                    Text("Download directory")
                        .font(DS.Typography.body)
                    Spacer()
                    Text(viewModel.settingsStore.model.outputFolder)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("general-download-directory-value")
                }
            }
        }
    }
}
