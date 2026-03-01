import Foundation
import SwiftUI

struct AdvancedTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var dependencyScan: YtDlpDependencyScan = .empty
    @State private var queueTemplateName = ""
    @State private var queueTemplateConcurrent = 2
    @State private var queueTemplateConnections = 8
    @State private var queueTemplateBandwidth = 0
    @State private var queueTemplateRemember = false
    @State private var scheduleEnabled = false
    @State private var scheduleStartHour = 0
    @State private var scheduleEndHour = 24
    @State private var scheduleWeekdaysCSV = "1,2,3,4,5,6,7"
    @State private var selectedTemplateID: UUID?

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let updatesDeferred = viewModel.updateActionsDeferredUntilQueueIdle

        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                DSSectionCard(title: "App Updates", subtitle: "Sparkle app update channel", icon: "app.badge.fill") {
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
                        DSButton(title: "Check app updates", icon: "arrow.down.app.fill", style: .secondary) {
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
                .accessibilityIdentifier("advanced-app-updates-card")

                DSSectionCard(title: "Engine Updates", subtitle: "Signed manifest + atomic install", icon: "engine.combustion.fill") {
                    Picker("Engine channel", selection: settings.engineChannel) {
                        Text("Stable").tag(EngineChannel.stable)
                        Text("Nightly").tag(EngineChannel.nightly)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("advanced-engine-channel-picker")

                    Picker("Engine update policy", selection: settings.engineUpdatePolicy) {
                        Text("Auto check + apply prompt").tag(EngineUpdatePolicy.autoCheckPromptApply)
                        Text("Manual check").tag(EngineUpdatePolicy.manualCheck)
                    }
                    .accessibilityIdentifier("advanced-engine-policy-picker")

                    HStack {
                        Text("Installed engine")
                        Spacer()
                        Text(viewModel.engineVersion)
                            .font(DS.Typography.caption)
                            .accessibilityIdentifier("advanced-engine-version-value")
                    }
                    HStack {
                        Text("Status")
                        Spacer()
                        Text(viewModel.engineUpdateStatus)
                            .font(DS.Typography.caption)
                            .accessibilityIdentifier("advanced-engine-status-value")
                    }

                    HStack(spacing: DS.Spacing.md) {
                        DSButton(title: "Check engine update", icon: "magnifyingglass", style: .secondary) {
                            viewModel.triggerEngineUpdateCheck()
                        }
                        .accessibilityIdentifier("advanced-check-engine-update")
                        .disabled(!viewModel.engineUpdateConfigured || updatesDeferred)
                        
                        DSButton(title: "Apply pending update", icon: "arrow.up.circle.fill", style: .primary) {
                            viewModel.triggerEngineUpdateApply()
                        }
                        .accessibilityIdentifier("advanced-apply-pending-update")
                        .disabled(!viewModel.engineUpdateConfigured || updatesDeferred)
                        Spacer()
                    }
                    .accessibilityIdentifier("advanced-engine-actions")
                    
                    if updatesDeferred {
                        HStack(spacing: DS.Spacing.xs) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(DS.Colors.warning)
                            Text("Engine updates are deferred while downloads are active and will run when the queue is idle.")
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.secondaryText)
                        }
                        .padding(DS.Spacing.xs)
                        .background(DS.Colors.warning.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                        .accessibilityIdentifier("advanced-engine-mutation-lock-helper")
                    }
                    if !viewModel.engineUpdateConfigured {
                        DSHelperText(text: "This channel has no signed manifest entries in the current build.")
                            .accessibilityIdentifier("advanced-engine-unconfigured-helper")
                    }
                }
                .accessibilityIdentifier("advanced-engine-updates-card")

                DSSectionCard(title: "Tooling", subtitle: "Installer and diagnostics", icon: "wrench.and.screwdriver.fill") {
                    HStack(spacing: DS.Spacing.md) {
                        DSButton(
                            title: viewModel.updateAllInFlight ? "Updating..." : "Update All (App + Engine + Dependencies)",
                            icon: "arrow.triangle.2.circlepath.circle.fill",
                            style: .primary
                        ) {
                            viewModel.runUpdateAll()
                        }
                        .accessibilityIdentifier("advanced-update-all")
                        .disabled(viewModel.updateAllInFlight || viewModel.dependencyCommandInFlight)
                        Spacer()
                    }

                    HStack {
                        Text("Update-all status")
                        Spacer()
                        Text(viewModel.updateAllStatus)
                            .font(DS.Typography.caption)
                            .accessibilityIdentifier("advanced-update-all-status")
                    }

                    if !viewModel.updateAllLastSummary.isEmpty {
                        Text(viewModel.updateAllLastSummary)
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                            .accessibilityIdentifier("advanced-update-all-summary")
                    }

                    HStack(spacing: DS.Spacing.md) {
                        DSButton(title: "Install Only Missing", icon: "plus.circle", style: .primary) {
                            viewModel.installDependencies(mode: .missingOnly)
                        }
                        .accessibilityIdentifier("advanced-install-only-missing-tools")
                        .disabled(viewModel.dependencyCommandInFlight || updatesDeferred)
                        
                        DSButton(title: "Update All Dependencies", icon: "arrow.clockwise", style: .secondary) {
                            viewModel.updateDependencies(mode: .missingOnly)
                        }
                        .accessibilityIdentifier("advanced-update-dependencies")
                        .disabled(viewModel.dependencyCommandInFlight || updatesDeferred)
                        Spacer()
                    }
                    
                    HStack(spacing: DS.Spacing.md) {
                        DSButton(title: "Open Install Preview…", icon: "terminal", style: .secondary) {
                            viewModel.installDependencies(mode: .prefilledTerminal)
                        }
                        .accessibilityIdentifier("advanced-open-install-command")
                        .disabled(viewModel.dependencyCommandInFlight || updatesDeferred)
                        
                        DSButton(title: "Open Update Preview…", icon: "terminal.fill", style: .secondary) {
                            viewModel.updateDependencies(mode: .prefilledTerminal)
                        }
                        .accessibilityIdentifier("advanced-open-update-command")
                        .disabled(viewModel.dependencyCommandInFlight || updatesDeferred)
                        
                        DSButton(title: "View Log", icon: "doc.text", style: .link) {
                            viewModel.viewInstallLog()
                        }
                        .accessibilityIdentifier("advanced-view-install-log")
                        Spacer()
                    }
                    
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text("Install preview")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                        Text(viewModel.installCommandPreview())
                            .font(DS.Typography.mono)
                            .lineLimit(2)
                            .accessibilityIdentifier("advanced-install-command-preview")
                        Text("Update preview")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                        Text(viewModel.updateCommandPreview())
                            .font(DS.Typography.mono)
                            .lineLimit(2)
                            .accessibilityIdentifier("advanced-update-command-preview")
                    }
                    
                    if updatesDeferred {
                        HStack(spacing: DS.Spacing.xs) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(DS.Colors.warning)
                            Text("Update actions are deferred while downloads are active and will resume automatically when the queue is idle.")
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.secondaryText)
                        }
                        .padding(DS.Spacing.xs)
                        .background(DS.Colors.warning.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                        .accessibilityIdentifier("advanced-tooling-mutation-lock-helper")
                    }
                    DSHelperText(text: "Dependencies are managed in-app from bundled binaries and write full output to install.log. One-click Update All also triggers Sparkle app update check and signed yt-dlp engine update flow.")
                }
                .accessibilityIdentifier("advanced-tooling-card")

                DSSectionCard(title: "yt-dlp Dependency Readiness", subtitle: "Upstream strongly recommended", icon: "checklist") {
                    dependencyRow(title: "ffmpeg", path: dependencyScan.ffmpeg)
                        .accessibilityIdentifier("advanced-readiness-ffmpeg")
                    dependencyRow(title: "ffprobe", path: dependencyScan.ffprobe)
                        .accessibilityIdentifier("advanced-readiness-ffprobe")
                    dependencyRow(title: "Deno runtime (preferred)", path: dependencyScan.deno)
                        .accessibilityIdentifier("advanced-readiness-runtime")
                    dependencyRow(title: "Node runtime (fallback)", path: dependencyScan.node)
                        .accessibilityIdentifier("advanced-readiness-runtime-fallback")
                    dependencyRow(title: "aria2c (optional transfer manager)", path: dependencyScan.aria2c)
                        .accessibilityIdentifier("advanced-readiness-aria2c")

                    HStack(spacing: DS.Spacing.md) {
                        DSButton(title: "Refresh scan", icon: "arrow.clockwise.circle", style: .secondary) {
                            refreshDependencyScan()
                        }
                        .accessibilityIdentifier("advanced-refresh-dependency-scan")
                        
                        DSButton(title: "Open dependencies info", icon: "info.circle", style: .secondary) {
                            viewModel.openYtDlpDependenciesWebsite()
                        }
                        .accessibilityIdentifier("advanced-open-ytdlp-dependencies")
                    }

                    Text(viewModel.installCommandPreview())
                        .font(DS.Typography.mono)
                        .padding(DS.Spacing.xs)
                        .background(DS.Colors.secondaryBackground)
                        .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                        .accessibilityIdentifier("advanced-readiness-brew-command")

                    DSHelperText(text: "For full yt-dlp YouTube coverage, keep Deno installed and use remote EJS components (`--remote-components ejs:github`). Node is used only as runtime fallback. No npm package is required.")
                }
                .accessibilityIdentifier("advanced-dependency-readiness-card")

                DSSectionCard(title: "yt-dlp References", subtitle: "Extractor/FAQ/Plugins/EJS docs", icon: "link") {
                    HStack(spacing: DS.Spacing.md) {
                        DSButton(title: "Extractors", style: .secondary) {
                            viewModel.openYtDlpExtractorsWebsite()
                        }
                        .accessibilityIdentifier("advanced-reference-extractors")
                        
                        DSButton(title: "FAQ", style: .secondary) {
                            viewModel.openYtDlpFAQWebsite()
                        }
                        .accessibilityIdentifier("advanced-reference-faq")
                        
                        DSButton(title: "Plugins", style: .secondary) {
                            viewModel.openYtDlpPluginsWebsite()
                        }
                        .accessibilityIdentifier("advanced-reference-plugins")
                        
                        DSButton(title: "EJS", style: .secondary) {
                            viewModel.openYtDlpEJSWebsite()
                        }
                        .accessibilityIdentifier("advanced-reference-ejs")
                        Spacer()
                    }
                    DSHelperText(text: "Use these upstream pages when tuning site-specific extractors, resolving failures, and validating EJS runtime behavior.")
                }
                .accessibilityIdentifier("advanced-references-card")

                DSSectionCard(title: "Queue Templates & Scheduler", subtitle: "Template-based queue defaults and time-window auto-start", icon: "calendar.badge.clock") {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        TextField("Template name", text: $queueTemplateName)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("advanced-queue-template-name")
                        Stepper("Max concurrent downloads: \(queueTemplateConcurrent)", value: $queueTemplateConcurrent, in: 1...4)
                            .accessibilityIdentifier("advanced-queue-template-concurrent")
                        Stepper("Connections per job: \(queueTemplateConnections)", value: $queueTemplateConnections, in: 1...8)
                            .accessibilityIdentifier("advanced-queue-template-connections")
                        Stepper("Bandwidth limit (KB/s): \(queueTemplateBandwidth)", value: $queueTemplateBandwidth, in: 0...100_000)
                            .accessibilityIdentifier("advanced-queue-template-bandwidth")
                        Toggle("Remember on resume", isOn: $queueTemplateRemember)
                            .accessibilityIdentifier("advanced-queue-template-remember")
                        HStack(spacing: DS.Spacing.md) {
                            DSButton(title: "Save template", icon: "square.and.arrow.down", style: .secondary) {
                                _ = viewModel.upsertQueueTemplate(
                                    id: nil,
                                    name: queueTemplateName,
                                    maxConcurrentDownloads: queueTemplateConcurrent,
                                    connectionsCount: queueTemplateConnections,
                                    bandwidthLimitKBps: queueTemplateBandwidth,
                                    rememberOnResume: queueTemplateRemember
                                )
                                loadQueuePlanningDraft()
                            }
                            .accessibilityIdentifier("advanced-queue-template-save")
                            DSButton(title: "Apply selected", icon: "checkmark.circle", style: .secondary) {
                                guard let selectedTemplateID else { return }
                                _ = viewModel.applyQueueTemplate(id: selectedTemplateID)
                            }
                            .disabled(selectedTemplateID == nil)
                            .accessibilityIdentifier("advanced-queue-template-apply")
                            DSButton(title: "Delete selected", icon: "trash", style: .secondary) {
                                guard let selectedTemplateID else { return }
                                _ = viewModel.removeQueueTemplate(id: selectedTemplateID)
                                if self.selectedTemplateID == selectedTemplateID {
                                    self.selectedTemplateID = nil
                                }
                                loadQueuePlanningDraft()
                            }
                            .disabled(selectedTemplateID == nil)
                            .accessibilityIdentifier("advanced-queue-template-delete")
                            Spacer()
                        }
                    }

                    if !viewModel.queueTemplates.isEmpty {
                        Picker("Stored templates", selection: $selectedTemplateID) {
                            Text("None").tag(Optional<UUID>.none)
                            ForEach(viewModel.queueTemplates) { template in
                                Text(template.name).tag(Optional(template.id))
                            }
                        }
                        .accessibilityIdentifier("advanced-queue-template-picker")
                    }

                    Divider()
                    Toggle("Enable auto-start schedule", isOn: $scheduleEnabled)
                        .accessibilityIdentifier("advanced-queue-schedule-enabled")
                    HStack {
                        Stepper("Start hour: \(scheduleStartHour)", value: $scheduleStartHour, in: 0...23)
                            .accessibilityIdentifier("advanced-queue-schedule-start")
                        Stepper("End hour: \(scheduleEndHour)", value: $scheduleEndHour, in: 0...24)
                            .accessibilityIdentifier("advanced-queue-schedule-end")
                    }
                    TextField("Allowed weekdays CSV (1=Sun ... 7=Sat)", text: $scheduleWeekdaysCSV)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("advanced-queue-schedule-weekdays")
                    HStack {
                        DSButton(title: "Save schedule", icon: "calendar.badge.plus", style: .secondary) {
                            _ = viewModel.updateQueueSchedulePolicy(
                                enabled: scheduleEnabled,
                                startHour: scheduleStartHour,
                                endHour: scheduleEndHour,
                                allowedWeekdaysCSV: scheduleWeekdaysCSV,
                                selectedTemplateID: selectedTemplateID
                            )
                            loadQueuePlanningDraft()
                        }
                        .accessibilityIdentifier("advanced-queue-schedule-save")
                        Spacer()
                        Text(viewModel.queueScheduleStatusSummary)
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                            .accessibilityIdentifier("advanced-queue-schedule-summary")
                    }
                    if let message = viewModel.queueSchedulingStatusMessage {
                        DSHelperText(text: message)
                    }
                }
                .accessibilityIdentifier("advanced-queue-planning-card")

                DSSectionCard(title: "Raw yt-dlp Arguments", subtitle: "Pass through unsupported flags", icon: "terminal.fill") {
                    TextField(
                        "--proxy socks5://127.0.0.1:1080 --download-sections \"*00:10-00:30\"",
                        text: settings.extraYtDlpArguments
                    )
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("extra-ytdlp-args")
                    DSHelperText(text: "Any valid yt-dlp flags can be entered here. They are appended to each run and support single/double quoted values.")
                }

                DSSectionCard(title: "Feature Flags", subtitle: "Rollout and troubleshooting", icon: "flag.fill") {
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
            loadQueuePlanningDraft()
        }
        .onChange(of: selectedTemplateID) { _, newValue in
            guard let newValue,
                  let template = viewModel.queueTemplates.first(where: { $0.id == newValue }) else { return }
            queueTemplateName = template.name
            queueTemplateConcurrent = template.maxConcurrentDownloads
            queueTemplateConnections = template.connectionsCount
            queueTemplateBandwidth = template.bandwidthLimitKBps
            queueTemplateRemember = template.rememberOnResume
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

    private func loadQueuePlanningDraft() {
        selectedTemplateID = viewModel.queueSchedulePolicy.selectedTemplateID
        scheduleEnabled = viewModel.queueSchedulePolicy.enabled
        scheduleStartHour = viewModel.queueSchedulePolicy.startHour
        scheduleEndHour = viewModel.queueSchedulePolicy.endHour
        scheduleWeekdaysCSV = viewModel.queueSchedulePolicyWeekdaysCSV
        if let selectedTemplateID,
           let template = viewModel.queueTemplates.first(where: { $0.id == selectedTemplateID }) {
            queueTemplateName = template.name
            queueTemplateConcurrent = template.maxConcurrentDownloads
            queueTemplateConnections = template.connectionsCount
            queueTemplateBandwidth = template.bandwidthLimitKBps
            queueTemplateRemember = template.rememberOnResume
        } else if queueTemplateName.isEmpty {
            queueTemplateConcurrent = max(1, min(4, viewModel.settingsStore.model.concurrentDownloads))
            queueTemplateConnections = max(1, min(8, viewModel.settingsStore.model.connectionsCount))
            queueTemplateBandwidth = max(0, viewModel.settingsStore.model.bandwidthLimitKBps)
            queueTemplateRemember = viewModel.settingsStore.model.rememberOnResume
        }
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
