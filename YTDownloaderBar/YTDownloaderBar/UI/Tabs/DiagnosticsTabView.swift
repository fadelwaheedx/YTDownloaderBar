import SwiftUI
import AppKit

struct DiagnosticsTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Diagnostics", subtitle: "Versions, logs, and support bundle") {
                HStack {
                    Text("Engine version")
                    Spacer()
                    Text(viewModel.engineVersion)
                        .font(DS.Typography.caption)
                }
                HStack {
                    Text("Engine update status")
                    Spacer()
                    Text(viewModel.engineUpdateStatus)
                        .font(DS.Typography.caption)
                }
                HStack {
                    Text("App update status")
                    Spacer()
                    Text(viewModel.appUpdateStatus)
                        .font(DS.Typography.caption)
                }

                HStack {
                    Button("Copy Debug Info") {
                        viewModel.copyDebugInfoToClipboard()
                    }
                    .accessibilityIdentifier("diagnostics-copy-debug")
                    Button("Export Support Bundle") {
                        if let bundleURL = viewModel.exportSupportBundle() {
                            NSWorkspace.shared.open(bundleURL)
                        }
                    }
                    .accessibilityIdentifier("diagnostics-export-support-bundle")
                    Button("View Run Log") {
                        viewModel.viewLog()
                    }
                    .accessibilityIdentifier("diagnostics-view-run-log")
                    Spacer()
                }
            }

            if !viewModel.installDiagnostics.isEmpty {
                DSSectionCard(title: "Install Diagnostics", subtitle: "Latest setup and dependency output") {
                    InstallDiagnosticConsole(entries: viewModel.installDiagnostics)
                        .accessibilityIdentifier("diagnostics-install-console")
                }
            }
        }
    }
}
