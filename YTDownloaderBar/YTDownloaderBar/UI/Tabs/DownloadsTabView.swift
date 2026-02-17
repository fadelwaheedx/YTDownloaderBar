import SwiftUI
import AppKit

struct DownloadsTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String
    @State private var showAdvancedOptions = false
    @State private var showAuthAdvanced = false
    @State private var forcePlaylistUI = false

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let inputAnalysis = viewModel.urlInputAnalysis(raw: urlText)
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
                                } else if item.state == .success {
                                    Button("Reveal") {
                                        let destination = item.outputFolder.isEmpty
                                            ? viewModel.settingsStore.model.outputFolder
                                            : item.outputFolder
                                        NSWorkspace.shared.open(URL(fileURLWithPath: destination))
                                    }
                                }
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
                Text("Reason: Domain/content policy")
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
                        ForEach(Array(inputAnalysis.blockedLinks.enumerated()), id: \.offset) { _, link in
                            HStack(alignment: .top, spacing: DS.Spacing.xs) {
                                Image(systemName: "hand.raised.fill")
                                    .foregroundStyle(DS.Colors.danger)
                                VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                    Text(link)
                                        .font(DS.Typography.caption)
                                        .lineLimit(1)
                                    Text(blockedReason(for: link))
                                        .font(DS.Typography.caption)
                                        .foregroundStyle(DS.Colors.secondaryText)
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
                    }

                    Spacer()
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
            }
        }
    }

    private func performanceCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        DSSectionCard(title: "Performance", subtitle: "Parallelism and limits") {
            Picker("Profile", selection: settings.performanceProfile) {
                Text("Balanced").tag(PerformanceProfile.balanced)
                Text("High Throughput").tag(PerformanceProfile.highThroughput)
                Text("Battery Saver").tag(PerformanceProfile.batterySaver)
                Text("Custom").tag(PerformanceProfile.custom)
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

    private func filteredInputExcludingBlocked(from analysis: URLInputAnalysis) -> String {
        analysis.rows
            .filter { $0.state != .blocked }
            .map(\.token)
            .joined(separator: "\n")
    }

    private func blockedReason(for token: String) -> String {
        guard let host = URLComponents(string: token)?.host, !host.isEmpty else {
            return "Adult-content keyword detected in the URL path or query."
        }
        return "Host \(host.lowercased()) matches blocked adult-domain policy."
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
}
