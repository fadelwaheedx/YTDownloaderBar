import SwiftUI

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
                    Text("Update-all status")
                    Spacer()
                    Text(viewModel.updateAllStatus)
                        .font(DS.Typography.caption)
                }
                if !viewModel.updateAllLastSummary.isEmpty {
                    Text(viewModel.updateAllLastSummary)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                }

                HStack {
                    Button("Copy Debug Info") {
                        viewModel.copyDebugInfoToClipboard()
                    }
                    .accessibilityIdentifier("diagnostics-copy-debug")
                    Button("Export Support Bundle") {
                        viewModel.exportAndOpenSupportBundle()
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

            DSSectionCard(title: "Live Run Log Tail", subtitle: "Redacted tail from latest run log") {
                HStack {
                    DSButton(title: "Refresh Tail", icon: "arrow.clockwise", style: .secondary) {
                        viewModel.refreshLiveRunLogTail(limit: 80)
                    }
                    .accessibilityIdentifier("diagnostics-refresh-tail")
                    Spacer()
                }

                if let path = viewModel.liveRunLogPath {
                    Text(path)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                        .lineLimit(1)
                }

                if viewModel.liveRunLogTail.isEmpty {
                    DSHelperText(text: "No run log tail available yet.")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                            ForEach(Array(viewModel.liveRunLogTail.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(DS.Typography.mono)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .frame(minHeight: 120, maxHeight: 220)
                    .padding(DS.Spacing.xs)
                    .background(DS.Colors.secondaryBackground)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                    .accessibilityIdentifier("diagnostics-live-tail")
                }
            }
        }
        .onAppear {
            viewModel.refreshLiveRunLogTail(limit: 80)
        }
    }
}
