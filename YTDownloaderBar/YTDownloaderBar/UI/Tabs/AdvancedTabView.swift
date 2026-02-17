import SwiftUI
import AppKit

struct AdvancedTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var dependencyScan: YtDlpDependencyScan = .empty

    var body: some View {
        let settings = $viewModel.settingsStore.model

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                DSSectionCard(title: "App Updates", subtitle: "Sparkle app update channel") {
                    HStack {
                        Text("App version")
                        Spacer()
                        Text(appVersionText())
                            .font(DS.Typography.caption)
                    }
                    HStack {
                        Text("Updater")
                        Spacer()
                        Text(viewModel.appUpdateReady ? "Ready" : viewModel.appUpdateStatus)
                            .font(DS.Typography.caption)
                    }
                    HStack {
                        Button("Check app updates") {
                            viewModel.checkForAppUpdates()
                        }
                        .accessibilityIdentifier("advanced-check-app-updates")
                        .disabled(!viewModel.appUpdateReady)
                        Spacer()
                    }
                    DSHelperText(text: viewModel.appUpdateReady
                        ? "App updates are managed separately from yt-dlp engine updates."
                        : "App updates are disabled until Sparkle feed URL and EdDSA key are configured.")
                }

                DSSectionCard(title: "Engine Updates", subtitle: "Signed manifest + atomic install") {
                    Picker("Engine channel", selection: settings.engineChannel) {
                        Text("Stable").tag(EngineChannel.stable)
                        Text("Nightly").tag(EngineChannel.nightly)
                    }
                    .pickerStyle(.segmented)

                    Picker("Engine update policy", selection: settings.engineUpdatePolicy) {
                        Text("Auto check + apply prompt").tag(EngineUpdatePolicy.autoCheckPromptApply)
                        Text("Manual check").tag(EngineUpdatePolicy.manualCheck)
                    }

                    HStack {
                        Text("Installed engine")
                        Spacer()
                        Text(viewModel.engineVersion)
                            .font(DS.Typography.caption)
                    }
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(viewModel.engineUpdateStatus)
                            .font(DS.Typography.caption)
                    }

                    HStack {
                        Button("Check engine update") {
                            viewModel.triggerEngineUpdateCheck()
                        }
                        .accessibilityIdentifier("advanced-check-engine-update")
                        .disabled(!viewModel.engineUpdateConfigured)
                        Button("Apply pending update") {
                            viewModel.triggerEngineUpdateApply()
                        }
                        .accessibilityIdentifier("advanced-apply-pending-update")
                        .disabled(!viewModel.engineUpdateConfigured)
                        Spacer()
                    }
                    if !viewModel.engineUpdateConfigured {
                        DSHelperText(text: "This channel has no signed manifest entries in the current build.")
                    }
                }

                DSSectionCard(title: "Tooling", subtitle: "Installer and diagnostics") {
                    HStack {
                        Button("Install Only Missing Tools") {
                            viewModel.installDependencies(mode: .missingOnly)
                        }
                        .accessibilityIdentifier("settings-install-only-missing-tools")
                        Button("Update Dependencies") {
                            viewModel.updateDependencies(mode: .missingOnly)
                        }
                        .accessibilityIdentifier("settings-update-dependencies")
                        Spacer()
                    }
                    HStack {
                        Button("Open Command…") {
                            viewModel.installDependencies(mode: .prefilledTerminal)
                        }
                        .accessibilityIdentifier("open-install-command")
                        Button("Open Update Command…") {
                            viewModel.updateDependencies(mode: .prefilledTerminal)
                        }
                        .accessibilityIdentifier("open-update-command")
                        Spacer()
                        Button("View Install Log") {
                            viewModel.viewInstallLog()
                        }
                    }
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Install command")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                        Text(viewModel.installCommandPreview())
                            .font(DS.Typography.mono)
                            .lineLimit(2)
                        Text("Update command")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                        Text(viewModel.updateCommandPreview())
                            .font(DS.Typography.mono)
                            .lineLimit(2)
                    }
                    DSHelperText(text: "Dependencies can be installed or updated independently from app updates. Commands use Homebrew/deno and write full output to install.log.")
                }

                DSSectionCard(title: "yt-dlp Dependency Readiness", subtitle: "Upstream strongly recommended") {
                    dependencyRow(title: "ffmpeg", path: dependencyScan.ffmpeg)
                    dependencyRow(title: "ffprobe", path: dependencyScan.ffprobe)
                    dependencyRow(title: "yt-dlp-ejs", path: dependencyScan.ytDlpEjs)
                    if let runtime = dependencyScan.javaScriptRuntime {
                        dependencyRow(title: "JavaScript runtime (\(runtime.name))", path: runtime.url)
                    } else {
                        dependencyRow(title: "JavaScript runtime (deno/node/bun/quickjs)", path: nil)
                    }
                    dependencyRow(title: "aria2c (optional transfer manager)", path: dependencyScan.aria2c)

                    HStack {
                        Button("Refresh dependency scan") {
                            refreshDependencyScan()
                        }
                        Button("Open yt-dlp dependencies") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp?tab=readme-ov-file#dependencies")!)
                        }
                    }

                    Text("brew install yt-dlp ffmpeg aria2 deno")
                        .font(DS.Typography.mono)
                        .padding(.top, DS.Spacing.xs)
                    Text("deno install -g -A -n yt-dlp-ejs npm:yt-dlp-ejs@latest")
                        .font(DS.Typography.mono)

                    DSHelperText(text: "For full yt-dlp coverage, install yt-dlp-ejs plus a JavaScript runtime (deno recommended). In-app install/update actions manage these dependencies without requiring an app update.")
                }

                DSSectionCard(title: "yt-dlp References", subtitle: "Extractor/FAQ/Plugins/EJS docs") {
                    HStack {
                        Button("Extractors") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/Extractors")!)
                        }
                        Button("FAQ") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/FAQ")!)
                        }
                        Button("Plugins") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/Plugins")!)
                        }
                        Button("EJS") {
                            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/EJS")!)
                        }
                        Spacer()
                    }
                    DSHelperText(text: "Use these upstream pages when tuning site-specific extractors, resolving failures, and validating EJS runtime behavior.")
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
                    DSHelperText(text: "Cookie and authentication options are configured in Network/Proxy.")
                }
            }
        }
        .onAppear {
            refreshDependencyScan()
        }
    }

    private func refreshDependencyScan() {
        dependencyScan = viewModel.toolLocator.scanYtDlpRecommendedDependencies()
    }

    private func appVersionText() -> String {
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        return "\(version) (\(build))"
    }

    private func dependencyRow(title: String, path: URL?) -> some View {
        HStack {
            Image(systemName: path == nil ? "xmark.circle.fill" : "checkmark.circle.fill")
                .foregroundStyle(path == nil ? DS.Colors.warning : DS.Colors.success)
            Text(title)
            Spacer()
            Text(path?.path ?? "Not found")
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(1)
        }
    }
}
