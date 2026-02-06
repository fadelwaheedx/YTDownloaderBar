import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: AppViewModel
    var onOpenPanel: () -> Void = {}
    @State private var showInstallerOutput = false

    var body: some View {
        let uiState = viewModel.downloadUIState

        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            installerSection

            HStack(spacing: DS.Spacing.xs) {
                DSBadge(text: uiState.phase.rawValue.capitalized, color: phaseColor(uiState.phase))
                Text(uiState.phase.rawValue.capitalized)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .accessibilityIdentifier("status-phase")
                if uiState.progress > 0 {
                    DSBadge(text: "\(Int(uiState.progress))%", color: DS.Colors.primaryAccent)
                }
                Spacer()
            }

            Text("Status: \(uiState.phase.rawValue.capitalized)")
                .font(DS.Typography.sectionTitle)
                .accessibilityIdentifier("status-text")
                .accessibilityValue(uiState.phase.rawValue.capitalized)

            if uiState.progress > 0 && uiState.phase == .downloading {
                ProgressView(value: uiState.progress, total: 100)
                    .accessibilityIdentifier("download-progress")
                HStack {
                    if !uiState.speed.isEmpty { Text(uiState.speed).font(DS.Typography.caption) }
                    Spacer()
                    if !uiState.eta.isEmpty { Text("ETA \(uiState.eta)").font(DS.Typography.caption) }
                }
                .foregroundStyle(DS.Colors.secondaryText)
            }

            if !uiState.lastLine.isEmpty {
                Text(uiState.lastLine)
                    .font(DS.Typography.caption)
                    .lineLimit(2)
                    .accessibilityIdentifier("last-log-line")
            }

            HStack {
                Button("View Log") { viewModel.viewLog() }
                Button("Open Panel…") { onOpenPanel() }
                    .accessibilityIdentifier("open-panel-from-popover")
                Spacer()
                if uiState.isCancelable {
                    Button("Cancel") { viewModel.cancel() }
                        .accessibilityIdentifier("cancel-download")
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(width: 360)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var installerSection: some View {
        switch viewModel.installerUIState {
        case .hidden:
            EmptyView()
        case .missing(let tools):
            installerBanner(
                title: "Missing tools",
                message: "Install required tools: \(tools.joined(separator: ", "))",
                color: DS.Colors.warning,
                showPrimaryActions: true
            )
        case .installing:
            installerBanner(
                title: "Installing tools",
                message: viewModel.installLastLine.isEmpty ? "Installation in progress…" : viewModel.installLastLine,
                color: DS.Colors.primaryAccent,
                showPrimaryActions: false
            )
        case .partial(let tools):
            installerBanner(
                title: "Partial install",
                message: "Still missing: \(tools.joined(separator: ", "))",
                color: DS.Colors.warning,
                showPrimaryActions: true
            )
        case .failed(let message):
            installerBanner(
                title: "Install failed",
                message: message,
                color: DS.Colors.danger,
                showPrimaryActions: true
            )
        }
    }

    private func installerBanner(title: String, message: String, color: Color, showPrimaryActions: Bool) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack {
                Text(title)
                    .font(DS.Typography.sectionTitle)
                    .foregroundStyle(color)
                Spacer()
                Button(showInstallerOutput ? "Hide Output" : "Installer Output") {
                    showInstallerOutput.toggle()
                }
                .buttonStyle(.link)
            }

            Text(message)
                .font(DS.Typography.body)

            if showPrimaryActions {
                HStack {
                    Button("Install Missing") { viewModel.installDependencies(mode: .missingOnly) }
                    Button("Open Command…") { viewModel.installDependencies(mode: .silentMissingOnly) }
                    Button("Open brew.sh") { viewModel.openBrewWebsite() }
                    Button("View Install Log") { viewModel.viewInstallLog() }
                }
            }

            if showInstallerOutput {
                InstallDiagnosticConsole(entries: viewModel.installDiagnostics)
                    .accessibilityIdentifier("install-diagnostics-console")
            }
        }
        .padding(DS.Spacing.sm)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(color.opacity(0.08))
                .overlay(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(color.opacity(0.3), lineWidth: 1)
                )
        )
        .accessibilityIdentifier("missing-tools-banner")
    }

    private func phaseColor(_ phase: DownloadUIState.Phase) -> Color {
        switch phase {
        case .idle:
            return DS.Colors.secondaryText
        case .preparing:
            return DS.Colors.primaryAccent
        case .downloading:
            return DS.Colors.primaryAccent
        case .success:
            return DS.Colors.success
        case .error:
            return DS.Colors.danger
        case .canceled:
            return DS.Colors.warning
        }
    }
}
