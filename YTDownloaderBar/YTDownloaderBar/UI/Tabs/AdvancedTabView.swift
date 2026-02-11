import SwiftUI

struct AdvancedTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model

        DSSectionCard(title: "Tooling", subtitle: "Installer and diagnostics") {
            HStack {
                Button("Install Only Missing Tools") {
                    viewModel.installDependencies(mode: .missingOnly)
                }
                .accessibilityIdentifier("install-only-missing-tools")
                Button("Open Command…") {
                    viewModel.installDependencies(mode: .silentMissingOnly)
                }
                .accessibilityIdentifier("open-install-command")
                Button("View Install Log") {
                    viewModel.viewInstallLog()
                }
            }
            DSHelperText(text: "Uses Homebrew to install missing dependencies and writes full output to install.log.")
        }

        DSSectionCard(title: "Raw yt-dlp Arguments", subtitle: "Pass through unsupported flags") {
            TextField(
                "--proxy socks5://127.0.0.1:1080 --download-sections \"*00:10-00:30\"",
                text: settings.extraYtDlpArguments
            )
            .accessibilityIdentifier("extra-ytdlp-args")
            DSHelperText(text: "Any valid yt-dlp flags can be entered here. They are appended to each run and support single/double quoted values.")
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
