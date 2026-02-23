import SwiftUI

struct DebugTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        DSSectionCard(title: "Runtime Debug", subtitle: "Live state") {
            Text("Download phase: \(viewModel.downloadUIState.phase.rawValue)")
            Text("Progress: \(Int(viewModel.downloadUIState.progress))%")
            Text("ETA: \(viewModel.downloadUIState.eta)")
            Text("Speed: \(viewModel.downloadUIState.speed)")
            Text("Install state: \(String(describing: viewModel.installState))")
            HStack {
                Button("Copy Debug Info") {
                    viewModel.copyDebugInfoToClipboard()
                }
                .accessibilityIdentifier("copy-debug-info")
                Button("Export Support Bundle") {
                    if let bundleURL = viewModel.exportSupportBundle() {
                        NSWorkspace.shared.open(bundleURL)
                    }
                }
                .accessibilityIdentifier("export-support-bundle")
            }
            if !viewModel.installDiagnostics.isEmpty {
                InstallDiagnosticConsole(entries: viewModel.installDiagnostics)
                    .accessibilityIdentifier("install-diagnostics-console")
            }
        }

        DSSectionCard(title: "Experiments", subtitle: "Toggle A/B testing flags", icon: "flask.fill") {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(FeatureFlag.allCases, id: \.self) { flag in
                    Toggle(flag.rawValue.replacingOccurrences(of: "_", with: " ").capitalized, isOn: Binding(
                        get: { viewModel.settingsStore.model.activeExperiments[flag.rawValue] == "true" },
                        set: { viewModel.settingsStore.model.activeExperiments[flag.rawValue] = $0 ? "true" : "false" }
                    ))
                    .accessibilityIdentifier("experiment-toggle-\(flag.rawValue)")
                }
            }
        }
    }
}
