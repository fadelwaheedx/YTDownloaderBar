import SwiftUI
import AppKit
import UniformTypeIdentifiers

private enum DownloadDetailsTab: String, CaseIterable, Identifiable {
    case download = "Download"
    case options = "Options"
    case connections = "Connections"

    var id: String { rawValue }
}

struct DownloadsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    @State private var showAdvancedOptions = false
    @State private var showAuthAdvanced = false
    @State private var forcePlaylistUI = false
    @State private var strictPINInput = ""
    @State private var showNewDownloadModal = false
    @State private var newDownloadURL = ""
    @State private var selectedDetailsItemID: UUID?
    @State private var selectedDetailsTab: DownloadDetailsTab = .download
    @State private var detailsBandwidthLimit = "0"
    @State private var detailsConnectionsCount = 8
    @State private var detailsRememberOnResume = false
    @State private var detailsShowCompletionDialog = true

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let inputAnalysis = viewModel.latestInputAnalysis
        let visibility = viewModel.panelVisibility(
            showAdvanced: showAdvancedOptions,
            showAuthAdvanced: showAuthAdvanced,
            forcePlaylistUI: forcePlaylistUI
        )

        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            sectionHeader(title: "Input", subtitle: "Paste links and trigger quick runs")
            quickRunCard(inputAnalysis: inputAnalysis, settings: settings)
            siteCapabilityCard(settings: settings, visibility: visibility)
            smartPresetsCard

            sectionHeader(title: "Live Queue", subtitle: "Current work and retries")
            queueCard

            sectionHeader(title: "Diagnostics & Actions", subtitle: "Blocked links, recovery, and output controls")
            blockedLaneCard(inputAnalysis: inputAnalysis, settings: settings)

            if let category = viewModel.lastErrorCategory, let message = viewModel.lastErrorMessage {
                lastErrorCard(category: category, message: message)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if visibility.showFormatPanel {
                mediaCard(settings: settings)
            }
            if visibility.showPlaylistPanel || visibility.showSubtitlesPanel {
                playlistAndSubtitlesCard(settings: settings, visibility: visibility)
            }
            if visibility.showChaptersPanel {
                chaptersCard(settings: settings)
            }
            if visibility.showMetadataPanel {
                metadataAndArtworkCard(settings: settings, visibility: visibility)
            }
            if visibility.showLivePanel {
                liveCard(settings: settings, visibility: visibility)
            }
            if visibility.showAuthPanel {
                authenticationCard(settings: settings)
            }
            if visibility.showNetworkPanel {
                performanceCard(settings: settings, visibility: visibility)
            }
            outputCard(settings: settings)
        }
        .onAppear {
            viewModel.syncInputAnalysis(raw: urlText)
        }
        .onChange(of: urlText) { _, newValue in
            viewModel.syncInputAnalysis(raw: newValue)
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: inputAnalysis.blockedLinks.count)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.downloadUIState.phase)
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: viewModel.queueFailedCount)
        .sheet(isPresented: $showNewDownloadModal) {
            newDownloadModal
        }
        .sheet(isPresented: Binding(
            get: { selectedDetailsItemID != nil },
            set: { newValue in
                if !newValue {
                    selectedDetailsItemID = nil
                }
            }
        )) {
            if let detailsID = selectedDetailsItemID,
               let details = viewModel.downloadDetails(for: detailsID) {
                detailsSheet(details: details)
            } else {
                VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                    Text("Details unavailable")
                        .font(DS.Typography.sectionTitle)
                    Button("Close") {
                        selectedDetailsItemID = nil
                    }
                }
                .padding(DS.Spacing.lg)
            }
        }
        .sheet(isPresented: Binding(
            get: { viewModel.showingCompletionDialog },
            set: { newValue in
                if !newValue {
                    viewModel.dismissCompletionDialog()
                }
            }
        )) {
            completionDialogSheet
        }
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            Text(title)
                .font(DS.Typography.sectionTitle)
            Text(subtitle)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
        }
    }

    private func quickRunCard(inputAnalysis: URLInputAnalysis, settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Quick Run", subtitle: "Muscle-memory lane: input, verify, run, cancel") {
            Picker("Mode", selection: settings.appMode) {
                Text("Simple").tag(AppMode.casual)
                Text("Pro").tag(AppMode.pro)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("downloads-mode-picker")

            Picker("Start behavior", selection: settings.jobStartPolicy) {
                Text("Auto-start").tag(JobStartPolicy.autoAfterValidation)
                Text("Manual queue").tag(JobStartPolicy.manual)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("start-policy-picker")

            HStack {
                Button("New Download…") {
                    newDownloadURL = ""
                    showNewDownloadModal = true
                }
                .accessibilityIdentifier("new-download-modal-open")
                Spacer()
            }

            TextEditor(text: $urlText)
                .font(DS.Typography.body)
                .frame(minHeight: 90)
                .padding(DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .stroke(Color.gray.opacity(0.25), lineWidth: 1)
                )
                .accessibilityIdentifier("input-urls")

            HStack(spacing: DS.Spacing.sm) {
                Text("\(inputAnalysis.readyLinks.count) links ready")
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("links-ready")
                if !inputAnalysis.invalidLinks.isEmpty {
                    DSBadge(text: "\(inputAnalysis.invalidLinks.count) invalid", color: DS.Colors.danger)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                if !inputAnalysis.duplicateLinks.isEmpty {
                    DSBadge(text: "\(inputAnalysis.duplicateLinks.count) duplicates", color: DS.Colors.warning)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                if !inputAnalysis.blockedLinks.isEmpty {
                    DSBadge(text: "\(inputAnalysis.blockedLinks.count) blocked", color: DS.Colors.danger)
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                Spacer()
            }

            if !inputAnalysis.rows.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(inputAnalysis.rows) { row in
                            HStack(spacing: DS.Spacing.xs) {
                                Image(systemName: rowIcon(row.state))
                                    .foregroundStyle(rowColor(row.state))
                                Text(row.token)
                                    .font(DS.Typography.caption)
                                    .lineLimit(1)
                                Spacer()
                                Text(row.state.rawValue.capitalized)
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(rowColor(row.state))
                            }
                        }
                    }
                    .padding(DS.Spacing.xs)
                }
                .frame(minHeight: 60, maxHeight: 140)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Colors.subtleBackground)
                )
                .accessibilityIdentifier("url-analysis-list")
            }

            HStack {
                Button("Paste from Clipboard") {
                    urlText = NSPasteboard.general.string(forType: .string) ?? ""
                    viewModel.syncInputAnalysis(raw: urlText)
                }
                .accessibilityIdentifier("paste-from-clipboard")
                Button(settings.jobStartPolicy.wrappedValue == .manual ? "Add to Queue" : "Start Download") {
                    let urls = URLParser.split(raw: urlText)
                    viewModel.startDownload(urls: urls)
                }
                .disabled(inputAnalysis.readyLinks.isEmpty || viewModel.largePlaylistConfirmationRequired)
                .accessibilityIdentifier("start-download")
                Spacer()
                if viewModel.downloadUIState.phase == .canceling {
                    Text("Canceling...")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.warning)
                        .accessibilityIdentifier("cancelling-state")
                } else if viewModel.downloadUIState.isCancelable {
                    Button("Cancel") {
                        viewModel.cancel()
                    }
                    .accessibilityIdentifier("panel-cancel-download")
                }
            }
        }
    }

    private var smartPresetsCard: some View {
        DSSectionCard(title: "Smart Presets", subtitle: "Choose speed/quality profile before starting") {
            Picker("Preset", selection: $viewModel.selectedPreset) {
                ForEach(SmartPreset.allCases) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("preset-picker")

            HStack {
                Button("Apply Preset") {
                    viewModel.applySmartPreset(viewModel.selectedPreset)
                }
                .accessibilityIdentifier("apply-preset")
                Spacer()
            }

            if let recommendation = viewModel.localRecommendation {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    HStack(spacing: DS.Spacing.xs) {
                        DSBadge(text: "Local Recommendation", color: DS.Colors.primaryAccent)
                        Text(recommendation.preset.title)
                            .font(DS.Typography.sectionTitle)
                    }

                    Text(recommendation.reason)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)

                    HStack {
                        Button("Apply Recommendation") {
                            _ = viewModel.applyLocalRecommendation()
                        }
                        .accessibilityIdentifier("apply-local-recommendation")
                        Spacer()
                        if recommendation.outputFolder != "<redacted>" {
                            Text(recommendation.outputFolder)
                                .font(DS.Typography.caption)
                                .foregroundStyle(DS.Colors.secondaryText)
                                .lineLimit(1)
                        }
                    }
                }
                .padding(DS.Spacing.xs)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Colors.subtleBackground)
                )
            }

            Text("Args summary: \(viewModel.presetArgumentSummary(viewModel.selectedPreset))")
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .accessibilityIdentifier("preset-arg-summary")
        }
    }

    private func siteCapabilityCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        let cap = viewModel.siteCapabilities
        return DSSectionCard(title: "Site & Flow", subtitle: "Detected capabilities and what will happen") {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                    Text("Detected site: \(cap.siteName ?? "Unknown")")
                        .font(DS.Typography.sectionTitle)
                    Text("Domain: \(cap.domain ?? "Unknown")")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                }
                Spacer()
                if viewModel.preflightInProgress {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    DSBadge(
                        text: cap.confidence.rawValue.capitalized,
                        color: cap.confidence == .high ? DS.Colors.success : DS.Colors.warning
                    )
                }
            }
            .accessibilityIdentifier("site-card")

            capabilityChipsRow(capabilities: cap)

            Text("What will happen: \(viewModel.whatWillHappenSummary)")
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .accessibilityIdentifier("what-will-happen")

            if let warning = viewModel.largePlaylistWarningText {
                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                    DSBadge(text: warning, color: DS.Colors.warning)
                        .accessibilityIdentifier("large-playlist-warning")
                    HStack {
                        Button("Download All") {
                            viewModel.confirmLargePlaylistDownload()
                        }
                        .accessibilityIdentifier("confirm-large-playlist")
                        Button("Use Range") {
                            settings.playlistMode.wrappedValue = .range
                            settings.playlistStart.wrappedValue = settings.playlistStart.wrappedValue ?? 1
                        }
                        .accessibilityIdentifier("large-playlist-use-range")
                        Spacer()
                    }
                }
            }

            if visibility.showAdvancedDrawer {
                Toggle("Show advanced options", isOn: $showAdvancedOptions)
                    .accessibilityIdentifier("show-advanced-options")
                if showAdvancedOptions {
                    Toggle("Force playlist panel", isOn: $forcePlaylistUI)
                        .accessibilityIdentifier("force-playlist-ui")
                    Toggle("Show authentication panel", isOn: $showAuthAdvanced)
                        .accessibilityIdentifier("show-auth-advanced")
                }
            }
        }
    }

    private func capabilityChipsRow(capabilities: SiteCapabilitySnapshot) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DS.Spacing.xs) {
                if capabilities.hasFormats { DSBadge(text: "Formats", color: DS.Colors.primaryAccent) }
                if capabilities.hasSubtitles || capabilities.hasAutoCaptions { DSBadge(text: "Subtitles", color: DS.Colors.primaryAccent) }
                if capabilities.hasChapters { DSBadge(text: "Chapters", color: DS.Colors.primaryAccent) }
                if capabilities.hasThumbnails { DSBadge(text: "Thumbnails", color: DS.Colors.primaryAccent) }
                if capabilities.isPlaylistDetected { DSBadge(text: "Playlist", color: DS.Colors.primaryAccent) }
                if capabilities.isLive { DSBadge(text: "Live", color: DS.Colors.warning) }
                if capabilities.authLikelyRequired { DSBadge(text: "Login", color: DS.Colors.warning) }
                if !capabilities.hasFormats &&
                    !capabilities.hasSubtitles &&
                    !capabilities.hasAutoCaptions &&
                    !capabilities.hasChapters &&
                    !capabilities.hasThumbnails &&
                    !capabilities.isPlaylistDetected &&
                    !capabilities.isLive &&
                    !capabilities.authLikelyRequired {
                    DSBadge(text: "No capabilities detected yet", color: DS.Colors.secondaryText)
                }
            }
        }
    }

    private var queueCard: some View {
        DSSectionCard(title: "Queue", subtitle: "Per-link run states and retry controls") {
            HStack(spacing: DS.Spacing.sm) {
                DSBadge(text: "\(viewModel.queueReadyCount) queued", color: DS.Colors.primaryAccent)
                DSBadge(text: "\(viewModel.queueRunningCount) active", color: DS.Colors.warning)
                DSBadge(text: "\(viewModel.queueFailedCount) failed", color: DS.Colors.danger)
                if viewModel.isQueuePaused {
                    DSBadge(text: "paused", color: DS.Colors.warning)
                }
                Spacer()
                if viewModel.isQueuePaused {
                    Button("Resume queue") {
                        viewModel.resumeQueue()
                    }
                    .accessibilityIdentifier("queue-resume")
                } else if viewModel.queueRunningCount > 0 {
                    Button("Pause after current") {
                        viewModel.pauseAfterCurrent()
                    }
                    .accessibilityIdentifier("queue-pause-after-current")
                }
                Button("Retry all failed") {
                    viewModel.retryAllFailed()
                }
                .disabled(viewModel.queueFailedCount == 0)
                .accessibilityIdentifier("queue-retry-all")
            }
            DSHelperText(text: "Queue runs one item at a time for deterministic recovery. Playlist parallelism is controlled inside each job.")

            if viewModel.queueItems.isEmpty {
                DSHelperText(text: "No queued links yet.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(viewModel.queueItems) { item in
                            HStack(spacing: DS.Spacing.xs) {
                                DSBadge(text: queueLabel(item.state), color: queueColor(item.state))
                                Text(item.url)
                                    .font(DS.Typography.caption)
                                    .lineLimit(1)
                                Spacer()
                                if item.state == .failed || item.state == .canceled {
                                    Button("Retry") {
                                        viewModel.retryQueueItem(item.id)
                                    }
                                    .accessibilityIdentifier("queue-retry-\(item.id.uuidString)")
                                } else if item.state == .running {
                                    Button("Pause") {
                                        viewModel.pauseQueueItem(item.id)
                                    }
                                    .accessibilityIdentifier("queue-pause-\(item.id.uuidString)")
                                } else if item.state == .paused {
                                    Button("Resume") {
                                        viewModel.resumeQueueItem(item.id)
                                    }
                                    .accessibilityIdentifier("queue-resume-\(item.id.uuidString)")
                                } else if item.state == .success {
                                    Button("Reveal") {
                                        let destination = item.outputFolder.isEmpty
                                            ? viewModel.settingsStore.model.outputFolder
                                            : item.outputFolder
                                        NSWorkspace.shared.open(URL(fileURLWithPath: destination))
                                    }
                                }
                                Button("Details") {
                                    openDetails(for: item.id)
                                }
                                .accessibilityIdentifier("queue-details-\(item.id.uuidString)")
                                Button("Remove") {
                                    viewModel.removeQueueItem(item.id)
                                }
                                .accessibilityIdentifier("queue-remove-\(item.id.uuidString)")
                            }
                            if let message = item.lastErrorMessage, !message.isEmpty {
                                Text(message)
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(DS.Colors.secondaryText)
                            }
                        }
                    }
                    .padding(DS.Spacing.xs)
                }
                .frame(minHeight: 80, maxHeight: 190)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Colors.subtleBackground)
                )
                .accessibilityIdentifier("queue-list")
            }
        }
    }

    private func blockedLaneCard(inputAnalysis: URLInputAnalysis, settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Blocked", subtitle: "Adult-content guardrail lane") {
            Picker("Safety Mode", selection: settings.safetyMode) {
                Text("Off").tag(SafetyMode.off)
                Text("Balanced").tag(SafetyMode.balanced)
                Text("Strict").tag(SafetyMode.strictAllowlistOnly)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("safety-mode-picker")

            HStack(spacing: DS.Spacing.sm) {
                DSBadge(text: "\(settings.safetyMode.wrappedValue == .off ? 0 : inputAnalysis.blockedLinks.count) blocked", color: DS.Colors.danger)
                Text("Reason: safety policy")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                Spacer()
            }

            if settings.safetyMode.wrappedValue == .off {
                DSHelperText(text: "Safety mode is off. Blocked entries are allowed.")
            } else if inputAnalysis.blockedLinks.isEmpty {
                DSHelperText(text: "No adult URLs are currently blocked in the input lane.")
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(Array(inputAnalysis.blockedLinks.enumerated()), id: \.offset) { index, link in
                            HStack(alignment: .top, spacing: DS.Spacing.xs) {
                                Image(systemName: "hand.raised.fill")
                                    .foregroundStyle(DS.Colors.danger)
                                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                    Text(link)
                                        .font(DS.Typography.caption)
                                        .lineLimit(1)
                                    Text(viewModel.safetyReason(for: link))
                                        .font(DS.Typography.caption)
                                        .foregroundStyle(DS.Colors.secondaryText)
                                }
                                if settings.safetyMode.wrappedValue == .strictAllowlistOnly {
                                    Button("Allow Domain") {
                                        viewModel.addBlockedURLDomainToAllowlist(link)
                                    }
                                    .buttonStyle(.borderless)
                                    .font(DS.Typography.caption)
                                    .accessibilityIdentifier("blocked-allow-domain-\(index)")
                                }
                                Spacer()
                            }
                        }
                    }
                    .padding(DS.Spacing.xs)
                }
                .frame(minHeight: 60, maxHeight: 140)
                .background(
                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                        .fill(DS.Colors.subtleBackground)
                )
                .accessibilityIdentifier("blocked-links-list")

                HStack {
                    Button("Keep Allowed URLs Only") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            urlText = inputAnalysis.readyLinks.joined(separator: "\n")
                        }
                        viewModel.syncInputAnalysis(raw: urlText)
                    }
                    .disabled(inputAnalysis.readyLinks.isEmpty)

                    Button("Remove Blocked Entries") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            urlText = filteredInputExcludingBlocked(from: inputAnalysis)
                        }
                        viewModel.syncInputAnalysis(raw: urlText)
                    }

                    Button("Clear Input") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            urlText = ""
                        }
                        viewModel.syncInputAnalysis(raw: urlText)
                    }

                    if settings.safetyMode.wrappedValue == .balanced {
                        Button("Request Override") {
                            viewModel.requestBalancedOverrideOnce()
                        }
                        .accessibilityIdentifier("request-balanced-override")
                    } else if settings.safetyMode.wrappedValue == .strictAllowlistOnly {
                        HStack(spacing: DS.Spacing.xs) {
                            SecureField("Strict PIN", text: $strictPINInput)
                                .frame(maxWidth: 160)
                                .accessibilityIdentifier("strict-pin-input")
                            Button("Set PIN") {
                                if viewModel.configureStrictPIN(strictPINInput) {
                                    strictPINInput = ""
                                }
                            }
                            .accessibilityIdentifier("strict-set-pin")
                            Button("Override Once") {
                                viewModel.requestStrictOverride(pin: strictPINInput)
                                strictPINInput = ""
                            }
                            .disabled(!viewModel.isStrictPINConfigured)
                            .accessibilityIdentifier("strict-override-once")
                        }
                    }

                    Spacer()
                }

                if viewModel.isStrictOverrideActive {
                    DSBadge(text: "Strict override active", color: DS.Colors.warning)
                        .accessibilityIdentifier("strict-override-active")
                }
                if let strictStatus = viewModel.strictOverrideStatusMessage {
                    DSHelperText(text: strictStatus)
                        .accessibilityIdentifier("strict-override-status")
                }
            }
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func lastErrorCard(category: DownloadErrorCategory, message: String) -> some View {
        DSSectionCard(title: "Last Error", subtitle: viewModel.errorCategoryTitle(category)) {
            Text(message)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(3)
            HStack {
                Button(viewModel.errorActionTitle(category)) {
                    viewModel.performErrorAction(for: category)
                }
                .accessibilityIdentifier("error-action-button")
                Spacer()
            }
        }
    }

    private func mediaCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Media", subtitle: "Format and compatibility") {
            Picker("Media Type", selection: settings.mediaType) {
                Text("Video with Audio").tag(MediaType.videoWithAudio)
                Text("Audio Only").tag(MediaType.audioOnly)
            }
            .pickerStyle(.segmented)

            if settings.mediaType.wrappedValue == .videoWithAudio {
                Picker("Quality", selection: settings.videoQuality) {
                    Text("Best").tag(VideoQuality.best)
                    Text("1440p").tag(VideoQuality.max1440)
                    Text("1080p").tag(VideoQuality.max1080)
                    Text("720p").tag(VideoQuality.max720)
                    Text("480p").tag(VideoQuality.max480)
                    Text("360p").tag(VideoQuality.max360)
                }
                Picker("Compatibility", selection: settings.compatibility) {
                    Text("Default").tag(CompatibilityPreset.default)
                    Text("Apple compatible").tag(CompatibilityPreset.appleCompatible)
                    Text("Android workaround").tag(CompatibilityPreset.androidWorkaround)
                    Text("Force H.264 recode").tag(CompatibilityPreset.forceH264Recode)
                }
            } else {
                Picker("Audio Format", selection: settings.audioFormat) {
                    Text("MP3").tag(AudioFormat.mp3)
                    Text("M4A").tag(AudioFormat.m4a)
                    Text("Opus").tag(AudioFormat.opus)
                    Text("FLAC").tag(AudioFormat.flac)
                }
            }
        }
    }

    private func playlistAndSubtitlesCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        DSSectionCard(title: "Playlist & Captions", subtitle: "Scope and subtitle controls") {
            if visibility.showPlaylistPanel {
                Picker("Playlist Mode", selection: settings.playlistMode) {
                    Text("Single").tag(PlaylistMode.single)
                    Text("Full Playlist").tag(PlaylistMode.full)
                    Text("Range").tag(PlaylistMode.range)
                }
                .pickerStyle(.segmented)

                if settings.playlistMode.wrappedValue == .range {
                    Stepper("Start: \(settings.playlistStart.wrappedValue ?? 1)", value: Binding(
                        get: { settings.playlistStart.wrappedValue ?? 1 },
                        set: { settings.playlistStart.wrappedValue = $0 }
                    ), in: 1...10000)
                    TextField("End (optional)", text: Binding(
                        get: { settings.playlistEnd.wrappedValue.map(String.init) ?? "" },
                        set: { settings.playlistEnd.wrappedValue = Int($0) }
                    ))
                }
            }

            if visibility.showSubtitlesPanel {
                Divider()
                Picker("Subtitle Mode", selection: settings.subtitleMode) {
                    Text("None").tag(SubtitleMode.none)
                    Text("Auto").tag(SubtitleMode.auto)
                    Text("All").tag(SubtitleMode.all)
                }
                .pickerStyle(.segmented)

                if settings.subtitleMode.wrappedValue == .auto {
                    TextField("Subtitle language code", text: Binding(
                        get: { settings.subtitleLanguage.wrappedValue ?? "en" },
                        set: { settings.subtitleLanguage.wrappedValue = $0 }
                    ))
                }
                if settings.subtitleMode.wrappedValue != .none {
                    Toggle("Embed Subtitles", isOn: settings.embedSubtitles)
                }
            }
        }
    }

    private func chaptersCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Chapters", subtitle: "Embed or split chapter markers") {
            Picker("Chapters", selection: settings.chaptersMode) {
                Text("None").tag(ChaptersMode.none)
                Text("Embed").tag(ChaptersMode.embed)
                Text("Split into files").tag(ChaptersMode.split)
            }
            .pickerStyle(.segmented)
        }
    }

    private func metadataAndArtworkCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        let isPro = settings.appMode.wrappedValue == .pro
        return DSSectionCard(title: "Metadata & Artwork", subtitle: "Post-processing metadata behavior") {
            Toggle("Embed metadata", isOn: settings.embedMetadata)
            if isPro && visibility.showAdvancedDrawer {
                Toggle("Embed thumbnail", isOn: settings.embedThumbnail)
            } else if settings.embedThumbnail.wrappedValue {
                DSHelperText(text: "Thumbnail embedding is enabled.")
            }
        }
    }

    private func liveCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        let isPro = settings.appMode.wrappedValue == .pro
        return DSSectionCard(title: "Live Stream", subtitle: "Live-specific controls") {
            Toggle("Live from start", isOn: settings.liveFromStart)
            if isPro && showAdvancedOptions && visibility.showAdvancedDrawer {
                TextField("Wait for video (seconds)", text: Binding(
                    get: { settings.waitForVideoSeconds.wrappedValue.map(String.init) ?? "" },
                    set: { settings.waitForVideoSeconds.wrappedValue = Int($0) }
                ))
                .accessibilityIdentifier("live-wait-for-video")
            }
        }
    }

    private func authenticationCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Authentication", subtitle: "Cookies and login-required sites") {
            Picker("Authentication Mode", selection: settings.authMode) {
                Text("None").tag(AuthMode.none)
                Text("Browser cookies").tag(AuthMode.cookiesFromBrowser)
                Text("cookies.txt file").tag(AuthMode.cookiesFile)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("auth-mode-picker")

            if settings.authMode.wrappedValue == .cookiesFromBrowser {
                TextField("Browser (chrome/safari/firefox)", text: Binding(
                    get: { settings.browserName.wrappedValue ?? "chrome" },
                    set: { settings.browserName.wrappedValue = $0 }
                ))
                .accessibilityIdentifier("auth-browser-name")
            } else if settings.authMode.wrappedValue == .cookiesFile {
                HStack {
                    TextField("cookies.txt path", text: Binding(
                        get: { settings.cookiesFilePath.wrappedValue ?? "" },
                        set: { settings.cookiesFilePath.wrappedValue = $0.isEmpty ? nil : $0 }
                    ))
                    .accessibilityIdentifier("auth-cookies-file-path")
                    Button("Choose…") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = false
                        panel.canChooseFiles = true
                        panel.allowedContentTypes = [.plainText]
                        if panel.runModal() == .OK, let url = panel.url {
                            settings.cookiesFilePath.wrappedValue = url.path
                        }
                    }
                }
            }
        }
    }

    private func performanceCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        DSSectionCard(title: "Performance", subtitle: "Parallelism and limits") {
            Picker("Profile", selection: settings.performanceProfile) {
                Text("Normal (8)").tag(PerformanceProfile.balanced)
                Text("Fast LAN (16)").tag(PerformanceProfile.highThroughput)
                Text("Unstable (4)").tag(PerformanceProfile.batterySaver)
                Text("Custom").tag(PerformanceProfile.custom)
            }

            if settings.performanceProfile.wrappedValue != .custom {
                Text(profileSummaryText(settings.performanceProfile.wrappedValue))
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
            }

            if settings.performanceProfile.wrappedValue == .custom {
                Stepper("Fragments: \(settings.fragments.wrappedValue)", value: settings.fragments, in: 1...32)
                Stepper("Parallel downloads: \(settings.concurrentDownloads.wrappedValue)", value: settings.concurrentDownloads, in: 1...12)
                if visibility.showAria2Toggle {
                    Stepper("aria2c connections: \(settings.aria2cConnections.wrappedValue)", value: settings.aria2cConnections, in: 1...16)
                }
                TextField("Rate limit (e.g. 1M or 500K)", text: Binding(
                    get: { settings.rateLimit.wrappedValue ?? "" },
                    set: { settings.rateLimit.wrappedValue = $0.isEmpty ? nil : $0 }
                ))
            }
            DSHelperText(text: "When throttling is detected, the app retries once with fewer connections automatically.")
        }
    }

    private func outputCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Output", subtitle: "Path, naming, and runtime behavior") {
            let outputRecipe = Binding<OutputRecipe>(
                get: { settings.outputRecipe.wrappedValue },
                set: { settings.outputRecipe.wrappedValue = $0 }
            )
            HStack {
                TextField("Output folder", text: settings.outputFolder)
                    .accessibilityIdentifier("output-folder")
                Button("Choose…") {
                    let panel = NSOpenPanel()
                    panel.canChooseDirectories = true
                    panel.canChooseFiles = false
                    if panel.runModal() == .OK, let url = panel.url {
                        settings.outputFolder.wrappedValue = url.path
                    }
                }
            }
            TextField("Filename template", text: settings.outputTemplate)
            Picker("Container", selection: Binding(
                get: { outputRecipe.wrappedValue.container },
                set: {
                    var next = outputRecipe.wrappedValue
                    next.container = $0
                    outputRecipe.wrappedValue = next
                }
            )) {
                Text("MP4").tag(OutputContainer.mp4)
                Text("MKV").tag(OutputContainer.mkv)
            }
            Picker("Video processing", selection: Binding(
                get: { outputRecipe.wrappedValue.transcodeMode },
                set: {
                    var next = outputRecipe.wrappedValue
                    next.transcodeMode = $0
                    outputRecipe.wrappedValue = next
                }
            )) {
                Text("Remux").tag(OutputTranscodeMode.remux)
                Text("Recode").tag(OutputTranscodeMode.recode)
            }
            Toggle("Extract audio", isOn: Binding(
                get: { outputRecipe.wrappedValue.extractAudio },
                set: {
                    var next = outputRecipe.wrappedValue
                    next.extractAudio = $0
                    outputRecipe.wrappedValue = next
                }
            ))
            if outputRecipe.wrappedValue.extractAudio {
                Picker("Audio output", selection: Binding(
                    get: { outputRecipe.wrappedValue.extractedAudioFormat },
                    set: {
                        var next = outputRecipe.wrappedValue
                        next.extractedAudioFormat = $0
                        outputRecipe.wrappedValue = next
                    }
                )) {
                    Text("M4A").tag(AudioFormat.m4a)
                    Text("MP3").tag(AudioFormat.mp3)
                    Text("Opus").tag(AudioFormat.opus)
                    Text("FLAC").tag(AudioFormat.flac)
                }
            }
            Picker("If file exists", selection: settings.outputConflictPolicy) {
                Text("Skip").tag(OutputConflictPolicy.skip)
                Text("Overwrite").tag(OutputConflictPolicy.overwrite)
                Text("Auto-rename").tag(OutputConflictPolicy.autoRename)
            }
            .accessibilityIdentifier("output-conflict-policy")
            DSHelperText(text: "Auto-rename appends a unique suffix per queued link.")

            Toggle("Run in background", isOn: settings.runInBackground)
            Toggle("Open folder when done", isOn: settings.openFolderWhenDone)
        }
    }

    private var newDownloadModal: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            HStack(spacing: DS.Spacing.xs) {
                Text("URL:")
                    .font(DS.Typography.sectionTitle)
                TextField("", text: $newDownloadURL)
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("new-download-url-field")
            }
            HStack {
                Spacer()
                Button("Download") {
                    let urls = URLParser.split(raw: newDownloadURL)
                    if !urls.isEmpty {
                        urlText = urls.joined(separator: "\n")
                        viewModel.syncInputAnalysis(raw: urlText)
                        viewModel.startDownload(urls: urls)
                    }
                    showNewDownloadModal = false
                }
                .disabled(newDownloadURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("new-download-submit")
                Button("Cancel") {
                    showNewDownloadModal = false
                }
                .accessibilityIdentifier("new-download-cancel")
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 520)
    }

    private func detailsSheet(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text(details.title)
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("download-details-title")
            Picker("Details Tab", selection: $selectedDetailsTab) {
                ForEach(DownloadDetailsTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("download-details-tabs")

            switch selectedDetailsTab {
            case .download:
                downloadDetailsTab(details: details)
            case .options:
                optionsDetailsTab(details: details)
            case .connections:
                connectionsDetailsTab(details: details)
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 760, minHeight: 560)
        .onAppear {
            syncDetailsDraft(from: details)
        }
    }

    private func downloadDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            if let sourceURL = URL(string: details.sourceURL) {
                Link(details.sourceURL, destination: sourceURL)
                    .font(DS.Typography.sectionTitle)
                    .accessibilityIdentifier("details-url-link")
            } else {
                Text(details.sourceURL)
                    .font(DS.Typography.sectionTitle)
            }

            Grid(alignment: .leading, horizontalSpacing: DS.Spacing.md, verticalSpacing: DS.Spacing.xs) {
                GridRow {
                    Text("Status")
                    Text(details.status)
                        .foregroundStyle(details.status == "Failed" ? DS.Colors.danger : DS.Colors.primaryAccent)
                }
                GridRow {
                    Text("File Size")
                    Text(details.fileSizeDisplay)
                }
                GridRow {
                    Text("Downloaded")
                    Text("\(readableByteCount(details.downloadedBytes)) (\(String(format: "%.2f", details.percent))%)")
                }
                GridRow {
                    Text("Bandwidth")
                    Text(details.speedBps > 0 ? "\(Int64(Double(details.speedBps) / 1024.0)) KB/sec" : "Unknown")
                }
                GridRow {
                    Text("Remaining Time")
                    Text(details.etaSec.map { "\($0) sec" } ?? "Unknown")
                }
                GridRow {
                    Text("Resumable")
                    Text(details.resumable ? "Yes" : "No")
                        .foregroundStyle(details.resumable ? DS.Colors.success : DS.Colors.secondaryText)
                }
            }
            .font(DS.Typography.sectionTitle)

            ProgressView(value: max(0, min(details.percent, 100)), total: 100)
                .controlSize(.large)
                .accessibilityIdentifier("details-main-progress")

            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                Text("Segments: \(details.connectionsCount)")
                    .font(DS.Typography.sectionTitle)
                    .foregroundStyle(DS.Colors.primaryAccent)
                HStack(spacing: 2) {
                    ForEach(Array(details.segments.enumerated()), id: \.offset) { _, level in
                        Rectangle()
                            .fill(DS.Colors.primaryAccent.opacity(max(0.1, min(1.0, level))))
                            .frame(maxWidth: .infinity, minHeight: 14, maxHeight: 14)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(Color.black.opacity(0.4), lineWidth: 1)
                )
            }

            HStack(spacing: DS.Spacing.md) {
                if details.canPause || details.canResume {
                    Button(details.pauseOrResumeLabel) {
                        if details.pauseOrResumeLabel == "Pause" {
                            viewModel.pauseQueueItem(details.jobID)
                        } else {
                            viewModel.resumeQueueItem(details.jobID)
                        }
                    }
                    .accessibilityIdentifier("details-pause-resume")
                }
                Button("Cancel") {
                    viewModel.cancelQueueItem(details.jobID)
                }
                .disabled(!details.canCancel)
                .accessibilityIdentifier("details-cancel")
                if viewModel.settingsStore.model.appMode == .pro {
                    Button("Remove & Delete Partial Files") {
                        viewModel.removeAndDeletePartialFiles(for: details.jobID)
                        selectedDetailsItemID = nil
                    }
                    .accessibilityIdentifier("details-remove-delete-partials")
                }
                Spacer()
                if details.status == "Completed", details.finalFilePath != nil {
                    Button("Open Folder") {
                        viewModel.openFolderForQueueItem(details.jobID)
                    }
                    Button("Open") {
                        viewModel.openFileForQueueItem(details.jobID)
                    }
                }
            }
        }
    }

    private func optionsDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Bandwidth")
                    .font(DS.Typography.sectionTitle)
                HStack(spacing: DS.Spacing.sm) {
                    Text("Limit Bandwidth to")
                    TextField("0", text: $detailsBandwidthLimit)
                        .frame(width: 120)
                        .textFieldStyle(.roundedBorder)
                    Text("KB/sec")
                    Button("Apply") {
                        let limit = Int(detailsBandwidthLimit) ?? 0
                        viewModel.applyDetailsOptions(
                            jobID: details.jobID,
                            bandwidthLimitKBps: limit,
                            rememberOnResume: detailsRememberOnResume,
                            showCompletionDialog: detailsShowCompletionDialog
                        )
                    }
                }
                Text("(0 or blank = No limit)")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.primaryAccent)
                Toggle("Remember on Resume", isOn: $detailsRememberOnResume)
            }
            Toggle("Show Completion Dialog", isOn: $detailsShowCompletionDialog)
        }
    }

    private func connectionsDetailsTab(details: DownloadDetailsViewModel) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                HStack {
                    Text("No")
                        .frame(width: 40, alignment: .leading)
                    Text("Status")
                    Spacer()
                }
                .font(DS.Typography.sectionTitle)
                Divider()
                ForEach(details.connectionRows) { row in
                    HStack {
                        Text("\(row.index)")
                            .frame(width: 40, alignment: .leading)
                        Text(row.status)
                        Spacer()
                    }
                    .font(DS.Typography.body)
                }
            }
            .padding(DS.Spacing.sm)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.sm)
                    .fill(DS.Colors.subtleBackground)
            )

            HStack(spacing: DS.Spacing.sm) {
                Text("Connections")
                Stepper(value: $detailsConnectionsCount, in: 1...32) {
                    Text("\(detailsConnectionsCount)")
                        .frame(width: 36)
                }
                Button("Apply") {
                    viewModel.applyDetailsConnections(
                        jobID: details.jobID,
                        connectionsCount: detailsConnectionsCount,
                        rememberOnResume: detailsRememberOnResume
                    )
                }
                Spacer()
            }

            Toggle("Remember on Resume", isOn: $detailsRememberOnResume)
        }
    }

    private var completionDialogSheet: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            Text("Download Completed")
                .font(.title2.weight(.semibold))
                .accessibilityIdentifier("completion-dialog-title")
            Text(viewModel.completionDialogFileName)
                .font(DS.Typography.sectionTitle)
            Text(viewModel.completionDialogFileSize)
                .font(DS.Typography.body)
                .foregroundStyle(DS.Colors.primaryAccent)
            HStack {
                Button("Open Folder") {
                    viewModel.openCompletionDialogFolder()
                }
                Button("Open") {
                    viewModel.openCompletionDialogFile()
                }
                Button("Close") {
                    viewModel.dismissCompletionDialog()
                }
                Spacer()
            }
        }
        .padding(DS.Spacing.lg)
        .frame(minWidth: 520)
    }

    private func openDetails(for itemID: UUID) {
        guard let details = viewModel.downloadDetails(for: itemID) else { return }
        syncDetailsDraft(from: details)
        selectedDetailsTab = .download
        selectedDetailsItemID = itemID
    }

    private func syncDetailsDraft(from details: DownloadDetailsViewModel) {
        detailsBandwidthLimit = "\(max(0, details.bandwidthLimitKBps))"
        detailsConnectionsCount = max(1, details.connectionsCount)
        detailsRememberOnResume = details.rememberOnResume
        detailsShowCompletionDialog = details.showCompletionDialog
    }

    private func readableByteCount(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "Unknown" }
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    private func filteredInputExcludingBlocked(from analysis: URLInputAnalysis) -> String {
        analysis.rows
            .filter { $0.state != .blocked }
            .map(\.token)
            .joined(separator: "\n")
    }

    private func rowColor(_ state: URLInputRowState) -> Color {
        switch state {
        case .valid:
            return DS.Colors.success
        case .duplicate:
            return DS.Colors.warning
        case .invalid:
            return DS.Colors.danger
        case .blocked:
            return DS.Colors.danger
        }
    }

    private func rowIcon(_ state: URLInputRowState) -> String {
        switch state {
        case .valid:
            return "checkmark.circle.fill"
        case .duplicate:
            return "doc.on.doc.fill"
        case .invalid:
            return "xmark.circle.fill"
        case .blocked:
            return "hand.raised.fill"
        }
    }

    private func queueColor(_ state: QueueItemState) -> Color {
        switch state {
        case .queued:
            return DS.Colors.primaryAccent
        case .running:
            return DS.Colors.warning
        case .paused:
            return DS.Colors.warning
        case .canceling:
            return DS.Colors.warning
        case .success:
            return DS.Colors.success
        case .failed:
            return DS.Colors.danger
        case .canceled:
            return DS.Colors.secondaryText
        }
    }

    private func queueLabel(_ state: QueueItemState) -> String {
        switch state {
        case .queued:
            return "Queued"
        case .running:
            return "Running"
        case .paused:
            return "Paused"
        case .canceling:
            return "Canceling"
        case .success:
            return "Done"
        case .failed:
            return "Failed"
        case .canceled:
            return "Canceled"
        }
    }

    private func profileSummaryText(_ profile: PerformanceProfile) -> String {
        switch profile {
        case .balanced:
            return "Normal profile: 8-way transfer defaults with moderate retry tuning."
        case .highThroughput:
            return "Fast LAN profile: higher split count and aggressive connection strategy."
        case .batterySaver:
            return "Unstable profile: fewer connections with larger segments for flaky links."
        case .custom:
            return "Custom profile: uses explicit fragment/concurrency settings."
        }
    }
}
