import SwiftUI

struct DownloadsAdvancedOptionsSection: View {
    @ObservedObject var viewModel: AppViewModel
    let visibility: PanelVisibility
    @Binding var showAdvancedOptions: Bool
    @Binding var showAuthAdvanced: Bool
    @Binding var forcePlaylistUI: Bool
    @Binding var showingCookiesFileImporter: Bool

    var body: some View {
        let settings = $viewModel.settingsStore.model
        
        VStack(alignment: .leading, spacing: DS.Spacing.lg) {
            if visibility.showAdvancedDrawer {
                DSSectionCard(title: "Advanced View Gating", subtitle: "Toggle visibility of specialized panels", icon: "eye.fill") {
                    Toggle("Show advanced options", isOn: $showAdvancedOptions)
                        .accessibilityIdentifier("show-advanced-options")
                        .accessibilityLabel("Show more settings for format, subtitles, and performance")
                    if showAdvancedOptions {
                        Toggle("Force playlist panel", isOn: $forcePlaylistUI)
                            .accessibilityIdentifier("force-playlist-ui")
                            .accessibilityLabel("Always show playlist range and mode controls")
                        Toggle("Show authentication panel", isOn: $showAuthAdvanced)
                            .accessibilityIdentifier("show-auth-advanced")
                            .accessibilityLabel("Show cookie and browser login settings")
                    }
                }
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
        }
    }

    private func mediaCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Media", subtitle: "Format and compatibility", icon: "play.rectangle.on.rectangle.fill") {
            let isPro = settings.appMode.wrappedValue == .pro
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

            if isPro {
                Divider()
                HStack {
                    DSButton(title: viewModel.formatInspectorInProgress ? "Inspecting..." : "Inspect Formats", icon: "list.bullet.rectangle.portrait", style: .secondary) {
                        viewModel.inspectFormatsForPrimaryURL()
                    }
                    .disabled(viewModel.formatInspectorInProgress)
                    .accessibilityIdentifier("format-inspect-button")
                    Spacer()
                    Text(viewModel.formatInspectorStatus)
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)
                        .lineLimit(1)
                }

                TextField("Custom format selector (-f)", text: Binding(
                    get: { settings.customFormatSelector.wrappedValue ?? "" },
                    set: { settings.customFormatSelector.wrappedValue = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("format-selector-field")

                TextField("Format sort expression (-S)", text: Binding(
                    get: { settings.customFormatSort.wrappedValue ?? "" },
                    set: { settings.customFormatSort.wrappedValue = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("format-sort-field")

                if !viewModel.formatInspectorOptions.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                            ForEach(viewModel.formatInspectorOptions.prefix(15)) { option in
                                Button {
                                    viewModel.applyFormatInspectorSelection(option)
                                } label: {
                                    HStack {
                                        Text(option.formatID)
                                            .font(DS.Typography.mono)
                                        Text(option.ext)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                        Text(option.resolution)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                        Spacer()
                                        if !option.note.isEmpty {
                                            Text(option.note)
                                                .font(DS.Typography.caption)
                                                .lineLimit(1)
                                                .foregroundStyle(DS.Colors.secondaryText)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                    .background(DS.Colors.secondaryBackground)
                    .clipShape(RoundedRectangle(cornerRadius: DS.Radius.sm))
                }
            }
        }
    }

    private func playlistAndSubtitlesCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        DSSectionCard(title: "Playlist & Captions", subtitle: "Scope and subtitle controls", icon: "list.dash.header.rectangle") {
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
                    .textFieldStyle(.roundedBorder)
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
                    .textFieldStyle(.roundedBorder)
                }
                if settings.subtitleMode.wrappedValue != .none {
                    Toggle("Embed Subtitles", isOn: settings.embedSubtitles)
                }
            }
        }
    }

    private func chaptersCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Chapters", subtitle: "Embed or split chapter markers", icon: "bookmark.fill") {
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
        return DSSectionCard(title: "Metadata & Artwork", subtitle: "Post-processing metadata behavior", icon: "tag.fill") {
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
        return DSSectionCard(title: "Live Stream", subtitle: "Live-specific controls", icon: "dot.radiowaves.left.and.right") {
            Toggle("Live from start", isOn: settings.liveFromStart)
            if isPro && showAdvancedOptions && visibility.showAdvancedDrawer {
                TextField("Wait for video (seconds)", text: Binding(
                    get: { settings.waitForVideoSeconds.wrappedValue.map(String.init) ?? "" },
                    set: { settings.waitForVideoSeconds.wrappedValue = Int($0) }
                ))
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("live-wait-for-video")
            }
        }
    }

    private func authenticationCard(settings: Binding<SettingsModel>) -> some View {
        DSSectionCard(title: "Authentication", subtitle: "Cookies and login-required sites", icon: "lock.shield.fill") {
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
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("auth-browser-name")
            } else if settings.authMode.wrappedValue == .cookiesFile {
                HStack {
                    TextField("cookies.txt path", text: Binding(
                        get: { settings.cookiesFilePath.wrappedValue ?? "" },
                        set: { settings.cookiesFilePath.wrappedValue = $0.isEmpty ? nil : $0 }
                    ))
                    .textFieldStyle(.roundedBorder)
                    .accessibilityIdentifier("auth-cookies-file-path")
                    
                    DSButton(title: "Choose…", icon: "doc.fill", style: .secondary) {
                        showingCookiesFileImporter = true
                    }
                }
            }
        }
    }

    private func performanceCard(settings: Binding<SettingsModel>, visibility: PanelVisibility) -> some View {
        DSSectionCard(title: "Performance", subtitle: "Parallelism and limits", icon: "gauge.with.dots.needle.67percent") {
            Picker("Profile", selection: settings.performanceProfile) {
                Text("Normal (4)").tag(PerformanceProfile.balanced)
                Text("Fast LAN (8 max)").tag(PerformanceProfile.highThroughput)
                Text("Unstable (4)").tag(PerformanceProfile.batterySaver)
                Text("Custom").tag(PerformanceProfile.custom)
            }

            if settings.performanceProfile.wrappedValue != .custom {
                Text(profileSummaryText(settings.performanceProfile.wrappedValue))
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
            }

            if settings.performanceProfile.wrappedValue == .custom {
                Stepper("Fragments: \(settings.fragments.wrappedValue)", value: settings.fragments, in: 1...8)
                Stepper("Parallel downloads: \(settings.concurrentDownloads.wrappedValue)", value: settings.concurrentDownloads, in: 1...4)
                    .disabled(settings.appMode.wrappedValue == .casual)
                if settings.appMode.wrappedValue == .casual {
                    DSHelperText(text: "Casual mode keeps parallel downloads fixed at 2.")
                }
                if visibility.showAria2Toggle {
                    Stepper("aria2c connections: \(settings.aria2cConnections.wrappedValue)", value: settings.aria2cConnections, in: 1...8)
                }
                TextField("Rate limit (e.g. 1M or 500K)", text: Binding(
                    get: { settings.rateLimit.wrappedValue ?? "" },
                    set: { settings.rateLimit.wrappedValue = $0.isEmpty ? nil : $0 }
                ))
                .textFieldStyle(.roundedBorder)
            }
            DSHelperText(text: "When throttling is detected, the app retries once with fewer connections automatically.")
        }
    }

    private func profileSummaryText(_ profile: PerformanceProfile) -> String {
        switch profile {
        case .balanced:
            return "Normal profile: 4-way transfer defaults with moderate retry tuning."
        case .highThroughput:
            return "Fast LAN profile: optimized split strategy up to 8 connections."
        case .batterySaver:
            return "Unstable profile: fewer connections with larger segments for flaky links."
        case .custom:
            return "Custom profile: uses explicit fragment/concurrency settings."
        }
    }
}
