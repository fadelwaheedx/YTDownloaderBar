import SwiftUI

struct AdvancedTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Tooling", subtitle: "Installer and diagnostics") {
            HStack {
                Button("Install Missing Tools") {
                    viewModel.installDependencies(mode: .missingOnly)
                }
                Button("Open Command…") {
                    viewModel.installDependencies(mode: .silentMissingOnly)
                }
                Button("View Install Log") {
                    viewModel.viewInstallLog()
                }
            }
            DSHelperText(text: "Uses Homebrew to install missing dependencies and writes full output to install.log.")
        }

        DSSectionCard(title: "Feature Flags", subtitle: "Rollout and troubleshooting") {
            Toggle("Use new settings UI", isOn: settings.newSettingsUI)
            DSHelperText(text: "Temporary rollout flag. Disable to return to the legacy panel for one release cycle.")

            Toggle("Show debug tab", isOn: settings.showDebugSettings)
            Toggle("Check for updates automatically", isOn: settings.checkForUpdatesAutomatically)
            Toggle("Disable keychain access", isOn: .constant(false))
                .disabled(true)
            DSHelperText(text: "Keychain access toggle is a planned enhancement.")
        }
    }
}
