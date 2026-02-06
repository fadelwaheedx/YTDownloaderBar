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
            if !viewModel.installDiagnostics.isEmpty {
                InstallDiagnosticConsole(entries: viewModel.installDiagnostics)
                    .accessibilityIdentifier("install-diagnostics-console")
            }
        }
    }
}
