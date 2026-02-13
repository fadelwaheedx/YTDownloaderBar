import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: AppViewModel
    var onOpenPanel: () -> Void = {}
    @State private var showInstallerOutput = false

    var body: some View {
        let uiState = viewModel.downloadUIState
        let glance = viewModel.menuBarGlanceState

        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            installerSection

            HStack(spacing: DS.Spacing.xs) {
                DSBadge(text: uiState.phaseText, color: phaseColor(uiState.phase))
                if uiState.progress > 0 {
                    DSBadge(text: "\(Int(uiState.progress))%", color: DS.Colors.primaryAccent)
                }
                if glance.phase == .blocked {
                    DSBadge(text: "Blocked", color: DS.Colors.danger)
                } else if glance.phase == .needsAttention {
                    DSBadge(text: "Needs Attention", color: DS.Colors.warning)
                }
                Spacer()
                Text("Queue \(viewModel.queueReadyCount) pending")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .accessibilityIdentifier("queue-pending-count")
            }

            Text("Status: \(uiState.phaseText)")
                .font(DS.Typography.sectionTitle)
                .accessibilityIdentifier("status-text")
                .accessibilityValue(uiState.phaseText)

            if let recommendation = viewModel.localRecommendation {
                recommendationGlance(recommendation)
            }

            timelineView(for: uiState.phase)
                .accessibilityIdentifier("status-timeline")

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

            if let category = viewModel.lastErrorCategory, let message = viewModel.lastErrorMessage {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    Text(viewModel.errorCategoryTitle(category))
                        .font(DS.Typography.sectionTitle)
                        .foregroundStyle(DS.Colors.danger)
                    Text(message)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                        .lineLimit(2)
                    Button(viewModel.errorActionTitle(category)) {
                        viewModel.performErrorAction(for: category)
                    }
                    .accessibilityIdentifier("popover-error-action")
                }
                .padding(DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Colors.danger.opacity(0.08))
                )
            }

            HStack {
                Button("View Log") { viewModel.viewLog() }
                Button("Open Panel…") { onOpenPanel() }
                    .accessibilityIdentifier("open-panel-from-popover")
                if (glance.phase == .blocked || glance.phase == .needsAttention), let recoveryTitle = glance.recoveryTitle {
                    Button(recoveryTitle) {
                        _ = viewModel.performMenuBarRecoveryAction(openPanel: onOpenPanel)
                    }
                    .accessibilityIdentifier("popover-recovery-action")
                }
                Spacer()
                if uiState.phase == .canceling {
                    Text("Canceling...")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.warning)
                        .accessibilityIdentifier("canceling-state")
                } else {
                    if viewModel.isQueuePaused {
                        Button("Resume queue") {
                            viewModel.resumeQueue()
                        }
                        .accessibilityIdentifier("popover-resume-queue")
                    } else if viewModel.queueRunningCount > 0 {
                        Button("Pause after current") {
                            viewModel.pauseAfterCurrent()
                        }
                        .accessibilityIdentifier("popover-pause-after-current")
                    }
                    if uiState.isCancelable {
                        Button("Cancel") { viewModel.cancel() }
                            .accessibilityIdentifier("cancel-download")
                    }
                }
            }
        }
        .padding(DS.Spacing.md)
        .frame(width: 360)
        .accessibilityElement(children: .contain)
        .onAppear {
            viewModel.refreshInstallerToolScan()
        }
    }

    private func recommendationGlance(_ recommendation: LocalRecommendation) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                DSBadge(text: "Recommended", color: DS.Colors.primaryAccent)
                Text(recommendation.preset.title)
                    .font(DS.Typography.sectionTitle)
                Spacer()
                Button("Apply") {
                    _ = viewModel.applyLocalRecommendation()
                }
                .accessibilityIdentifier("popover-apply-recommendation")
            }
            Text(recommendation.reason)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(2)
        }
        .padding(DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.primaryAccent.opacity(0.08))
        )
    }

    private func timelineView(for phase: DownloadUIState.Phase) -> some View {
        let steps = ["Preparing", "Downloading", "Post-processing", "Done"]
        let activeIndex = timelineIndex(for: phase)

        return HStack(spacing: DS.Spacing.xs) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, label in
                HStack(spacing: DS.Spacing.xs) {
                    Circle()
                        .fill(index <= activeIndex ? DS.Colors.primaryAccent : DS.Colors.secondaryText.opacity(0.3))
                        .frame(width: 8, height: 8)
                    Text(label)
                        .font(DS.Typography.caption)
                        .foregroundStyle(index <= activeIndex ? Color.primary : DS.Colors.secondaryText)
                    if index < steps.count - 1 {
                        Rectangle()
                            .fill(index < activeIndex ? DS.Colors.primaryAccent : DS.Colors.secondaryText.opacity(0.25))
                            .frame(width: 14, height: 1)
                    }
                }
            }
        }
    }

    private func timelineIndex(for phase: DownloadUIState.Phase) -> Int {
        switch phase {
        case .idle, .preparing:
            return 0
        case .downloading:
            return 1
        case .postProcessing, .canceling:
            return 2
        case .success:
            return 3
        case .error, .canceled:
            return 2
        }
    }

    @ViewBuilder
    private var installerSection: some View {
        switch viewModel.installerUIState {
        case .hidden:
            EmptyView()
        case .missingRequired(let tools):
            installerBanner(
                title: "Missing tools",
                message: "Install required tools: \(tools.joined(separator: ", "))",
                color: DS.Colors.warning,
                actionSet: viewModel.installerActionSet
            )
        case .advisoryOptional(let tools):
            installerBanner(
                title: "Optional tools missing",
                message: "Optional tools missing: \(tools.joined(separator: ", ")). Downloads remain available.",
                color: DS.Colors.primaryAccent,
                actionSet: viewModel.installerActionSet
            )
        case .installing:
            installerBanner(
                title: "Installing tools",
                message: viewModel.installLastLine.isEmpty ? "Installation in progress..." : viewModel.installLastLine,
                color: DS.Colors.primaryAccent,
                actionSet: viewModel.installerActionSet
            )
        case .partialRequired(let tools):
            installerBanner(
                title: "Partial install",
                message: "Still missing required tools: \(tools.joined(separator: ", "))",
                color: DS.Colors.warning,
                actionSet: viewModel.installerActionSet
            )
        case .failed(let message):
            installerBanner(
                title: "Install failed",
                message: message,
                color: DS.Colors.danger,
                actionSet: viewModel.installerActionSet
            )
        }
    }

    private func installerBanner(title: String, message: String, color: Color, actionSet: InstallerActionSet) -> some View {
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

            if actionSet != .hidden {
                HStack {
                    switch actionSet {
                    case .blockingRequired:
                        Button("Install Only Missing Tools") { viewModel.installDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("install-only-missing-tools")
                        Button("Open Command…") { viewModel.installDependencies(mode: .prefilledTerminal) }
                            .accessibilityIdentifier("open-install-command")
                        Button("Open brew.sh") { viewModel.openBrewWebsite() }
                    case .advisoryOptional:
                        Button("Install Optional Tools") { viewModel.installDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("install-only-missing-tools")
                    case .hidden:
                        EmptyView()
                    }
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
        case .preparing, .downloading, .postProcessing:
            return DS.Colors.primaryAccent
        case .canceling, .canceled:
            return DS.Colors.warning
        case .success:
            return DS.Colors.success
        case .error:
            return DS.Colors.danger
        }
    }
}
