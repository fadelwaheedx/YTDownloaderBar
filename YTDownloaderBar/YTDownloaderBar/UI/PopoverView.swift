import SwiftUI

struct PopoverView: View {
    @ObservedObject var viewModel: AppViewModel
    var onOpenPanel: () -> Void = {}
    @State private var showInstallerOutput = false
    @State private var focusedStep: WorkflowStep?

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

            queueSummaryRow

            if let recommendation = viewModel.localRecommendation {
                recommendationGlance(recommendation)
            }

            timelineView(for: uiState.phase)
                .accessibilityIdentifier("status-timeline")

            constructiveHint(for: resolvedStep(for: uiState.phase), uiState: uiState, glance: glance)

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

            footerActions(uiState: uiState, glance: glance)
        }
        .padding(DS.Spacing.md)
        .frame(width: 420)
        .accessibilityElement(children: .contain)
        .onAppear {
            viewModel.refreshInstallerToolScan()
            focusedStep = nil
        }
        .onChange(of: uiState.phase) {
            focusedStep = nil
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
        let activeStep = workflowStep(for: phase)
        return HStack(spacing: DS.Spacing.xxs) {
            ForEach(WorkflowStep.allCases) { step in
                if step != .preparing {
                    Rectangle()
                        .fill(step.rawValue <= activeStep.rawValue ? DS.Colors.primaryAccent : DS.Colors.secondaryText.opacity(0.25))
                        .frame(width: 10, height: 1)
                }

                Button {
                    focusedStep = step
                } label: {
                    HStack(spacing: DS.Spacing.xxs) {
                        Circle()
                            .fill(stepColor(step: step, activeStep: activeStep))
                            .frame(width: focusedStep == step ? 10 : 8, height: focusedStep == step ? 10 : 8)
                        Text(step.title)
                            .font(DS.Typography.caption)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(step.rawValue <= activeStep.rawValue ? Color.primary : DS.Colors.secondaryText)
                    }
                    .padding(.horizontal, DS.Spacing.xxs)
                    .padding(.vertical, DS.Spacing.xxs)
                    .background(
                        Capsule()
                            .fill((focusedStep == step ? DS.Colors.primaryAccent : Color.clear).opacity(0.12))
                    )
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(step.title)
                .accessibilityValue(step == activeStep ? "current" : "pending")
                .accessibilityIdentifier("status-step-\(step.rawValue)")
            }
        }
    }

    private func timelineIndex(for phase: DownloadUIState.Phase) -> Int {
        WorkflowTimelineMapper.index(for: phase)
    }

    private func workflowStep(for phase: DownloadUIState.Phase) -> WorkflowStep {
        WorkflowStep(rawValue: timelineIndex(for: phase)) ?? .preparing
    }

    private func resolvedStep(for phase: DownloadUIState.Phase) -> WorkflowStep {
        focusedStep ?? workflowStep(for: phase)
    }

    private func stepColor(step: WorkflowStep, activeStep: WorkflowStep) -> Color {
        if step.rawValue <= activeStep.rawValue {
            return phaseColor(for: step)
        }
        return DS.Colors.secondaryText.opacity(0.3)
    }

    private var queueSummaryRow: some View {
        HStack(spacing: DS.Spacing.xs) {
            DSBadge(text: "\(viewModel.queueReadyCount) queued", color: DS.Colors.primaryAccent)
            DSBadge(text: "\(viewModel.queueRunningCount) active", color: DS.Colors.warning)
            if viewModel.queueFailedCount > 0 {
                DSBadge(text: "\(viewModel.queueFailedCount) failed", color: DS.Colors.danger)
            }
            if viewModel.isQueuePaused {
                DSBadge(text: "paused", color: DS.Colors.warning)
            }
        }
    }

    @ViewBuilder
    private func constructiveHint(for step: WorkflowStep, uiState: DownloadUIState, glance: MenuBarGlanceState) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                DSBadge(text: "Step", color: phaseColor(for: step))
                Text(step.title)
                    .font(DS.Typography.sectionTitle)
                    .lineLimit(1)
                Spacer()
                if focusedStep != nil {
                    Button("Follow current") {
                        focusedStep = nil
                    }
                    .buttonStyle(.link)
                    .accessibilityIdentifier("status-follow-current")
                }
            }

            Text(stepMessage(step: step, uiState: uiState))
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: DS.Spacing.xs) {
                switch step {
                case .preparing:
                    if viewModel.isQueuePaused {
                        Button("Resume queue") {
                            viewModel.resumeQueue()
                        }
                        .accessibilityIdentifier("popover-resume-queue")
                    } else {
                        Button("Open Panel…") { onOpenPanel() }
                            .accessibilityIdentifier("open-panel-from-popover")
                    }
                case .downloading:
                    if viewModel.queueRunningCount > 0, !viewModel.isQueuePaused {
                        Button("Pause after current") {
                            viewModel.pauseAfterCurrent()
                        }
                        .accessibilityIdentifier("popover-pause-after-current")
                    }
                    if uiState.isCancelable {
                        Button("Cancel") { viewModel.cancel() }
                            .accessibilityIdentifier("cancel-download")
                    }
                case .postProcessing:
                    Button("View Log") { viewModel.viewLog() }
                    if uiState.isCancelable {
                        Button("Cancel") { viewModel.cancel() }
                            .accessibilityIdentifier("cancel-download")
                    }
                case .done:
                    if viewModel.queueFailedCount > 0 {
                        Button("Retry failed") {
                            viewModel.retryAllFailed()
                        }
                    }
                    Button("Open Panel…") { onOpenPanel() }
                        .accessibilityIdentifier("open-panel-from-popover")
                }

                if (glance.phase == .blocked || glance.phase == .needsAttention), let recoveryTitle = glance.recoveryTitle {
                    Button(recoveryTitle) {
                        _ = viewModel.performMenuBarRecoveryAction(openPanel: onOpenPanel)
                    }
                    .accessibilityIdentifier("popover-recovery-action")
                }
            }
        }
        .padding(DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(phaseColor(for: step).opacity(0.08))
        )
    }

    private func stepMessage(step: WorkflowStep, uiState: DownloadUIState) -> String {
        switch step {
        case .preparing:
            if viewModel.isQueuePaused {
                return "Queue is paused after the current item. Resume when you are ready."
            }
            if viewModel.queueReadyCount == 0 && viewModel.queueRunningCount == 0 {
                return "Queue is idle. Add URLs in the panel or use clipboard capture to enqueue downloads."
            }
            return "Validating tools and preparing metadata before transfers start."
        case .downloading:
            if uiState.progress > 0 {
                return "Transfer is active at \(uiState.speed.isEmpty ? "current network speed" : uiState.speed). You can pause after the current item to avoid partial queue work."
            }
            return "Downloading media fragments and collecting progress telemetry."
        case .postProcessing:
            return "Download is complete. Finalizing media output (merge/remux/recode) and writing metadata."
        case .done:
            if viewModel.queueFailedCount > 0 {
                return "Some items failed. Retry failed items or open diagnostics from the log bundle."
            }
            if uiState.phase == .canceled {
                return "Download was canceled. You can resume queued items or start a new run."
            }
            if viewModel.queueReadyCount > 0 {
                return "Current item finished. More items are waiting in queue."
            }
            return "Everything is complete. Add another URL or review output in the panel."
        }
    }

    @ViewBuilder
    private func footerActions(uiState: DownloadUIState, glance: MenuBarGlanceState) -> some View {
        HStack {
            Button(viewModel.updateAllInFlight ? "Updating..." : "Update All") { viewModel.runUpdateAll() }
                .accessibilityIdentifier("popover-footer-update-all")
                .disabled(viewModel.updateAllInFlight)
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
            }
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
                title: "Additional tools missing",
                message: "Additional tools missing: \(tools.joined(separator: ", ")). Some acceleration features may be unavailable.",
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

            Text("Update-all: \(viewModel.updateAllStatus)")
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)

            if !viewModel.updateAllLastSummary.isEmpty {
                Text(viewModel.updateAllLastSummary)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .lineLimit(2)
            }

            if actionSet != .hidden {
                HStack {
                    switch actionSet {
                    case .blockingRequired:
                        Button(viewModel.updateAllInFlight ? "Updating..." : "Update All") { viewModel.runUpdateAll() }
                            .accessibilityIdentifier("popover-update-all")
                            .disabled(viewModel.updateAllInFlight)
                        Button("Install Only Missing Tools") { viewModel.installDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("install-only-missing-tools")
                        Button("Update All Dependencies") { viewModel.updateDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("popover-update-dependencies")
                        Button("Open Install Preview…") { viewModel.installDependencies(mode: .prefilledTerminal) }
                            .accessibilityIdentifier("open-install-command")
                        Button("Open Update Preview…") { viewModel.updateDependencies(mode: .prefilledTerminal) }
                            .accessibilityIdentifier("open-update-command")
                        Button("Open Dependencies Info") { viewModel.openYtDlpDependenciesWebsite() }
                    case .advisoryOptional:
                        Button(viewModel.updateAllInFlight ? "Updating..." : "Update All") { viewModel.runUpdateAll() }
                            .accessibilityIdentifier("popover-update-all")
                            .disabled(viewModel.updateAllInFlight)
                        Button("Install Optional Tools") { viewModel.installDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("install-optional-tools")
                        Button("Update All Dependencies") { viewModel.updateDependencies(mode: .missingOnly) }
                            .accessibilityIdentifier("popover-update-dependencies")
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
    }

    private func phaseColor(_ phase: DownloadUIState.Phase) -> Color {
        switch phase {
        case .idle:
            return DS.Colors.secondaryText
        case .preparing, .downloading, .postProcessing:
            return DS.Colors.primaryAccent
        case .paused, .canceling, .canceled:
            return DS.Colors.warning
        case .success:
            return DS.Colors.success
        case .error:
            return DS.Colors.danger
        }
    }

    private func phaseColor(for step: WorkflowStep) -> Color {
        switch step {
        case .preparing, .downloading:
            return DS.Colors.primaryAccent
        case .postProcessing:
            return DS.Colors.warning
        case .done:
            if viewModel.queueFailedCount > 0 {
                return DS.Colors.danger
            }
            return DS.Colors.success
        }
    }
}

enum PopoverTestHookGate {
    static let debugBuildSupportsUITestHooks: Bool = {
        #if DEBUG
        true
        #else
        false
        #endif
    }()

    static func shouldExposeWorkflowStepHelper(
        arguments: [String],
        buildAllowsUITestHooks: Bool = debugBuildSupportsUITestHooks
    ) -> Bool {
        guard buildAllowsUITestHooks,
              arguments.contains("--uitest"),
              arguments.contains("--uitest-open-popover") else {
            return false
        }
        return true
    }
}

private enum WorkflowStep: Int, CaseIterable, Identifiable {
    case preparing = 0
    case downloading = 1
    case postProcessing = 2
    case done = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .preparing:
            return "Preparing"
        case .downloading:
            return "Downloading"
        case .postProcessing:
            return "Post-processing"
        case .done:
            return "Done"
        }
    }
}

enum WorkflowTimelineMapper {
    static func index(for phase: DownloadUIState.Phase) -> Int {
        switch phase {
        case .idle, .preparing:
            return 0
        case .downloading, .paused:
            return 1
        case .postProcessing, .canceling:
            return 2
        case .success, .error, .canceled:
            return 3
        }
    }
}
