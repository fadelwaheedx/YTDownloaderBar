import Foundation
import SwiftUI

struct SitesProfilesTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var profilePreset: SmartPreset = .balanced
    @State private var profilePlaylistMode: PlaylistMode = .full
    @State private var profileSubtitleLanguage = ""
    @State private var profileFormatSelector = ""
    @State private var profileFormatSort = ""
    @State private var supportedSitesQuery = ""
    @State private var statusMessage: String?

    private var detectedDomain: String? {
        viewModel.siteCapabilities.domain?.lowercased()
    }

    var body: some View {
        let capabilities = viewModel.siteCapabilities

        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Sites & Profiles", subtitle: "Detected site capabilities and default profile hints") {
                HStack {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Detected site: \(capabilities.siteName ?? "Unknown")")
                            .font(DS.Typography.sectionTitle)
                            .accessibilityIdentifier("sites-detected-site")
                        Text("Extractor: \(capabilities.extractorKey ?? "Unknown")")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                            .accessibilityIdentifier("sites-extractor")
                        Text("Domain: \(capabilities.domain ?? "Unknown")")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                            .accessibilityIdentifier("sites-domain")
                    }
                    Spacer()
                    DSBadge(text: capabilities.confidence.rawValue.capitalized, color: capabilities.confidence == .high ? DS.Colors.success : DS.Colors.warning)
                }
                capabilityRows(capabilities: capabilities)
            }

            DSSectionCard(title: "Site Profile", subtitle: "Persist default behavior per detected domain") {
                if let detectedDomain {
                    Text("Editing profile for \(detectedDomain)")
                        .font(DS.Typography.caption)
                        .foregroundStyle(DS.Colors.secondaryText)

                    Picker("Default preset", selection: $profilePreset) {
                        ForEach(SmartPreset.allCases) { preset in
                            Text(preset.title).tag(preset)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("sites-profile-preset-picker")

                    Picker("Default playlist", selection: $profilePlaylistMode) {
                        Text("Single").tag(PlaylistMode.single)
                        Text("Full").tag(PlaylistMode.full)
                        Text("Range").tag(PlaylistMode.range)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("sites-profile-playlist-picker")

                    TextField("Default subtitle language (optional)", text: $profileSubtitleLanguage)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("sites-profile-subtitle-language")

                    TextField("Preferred format selector (-f, optional)", text: $profileFormatSelector)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("sites-profile-format-selector")

                    TextField("Preferred format sort (-S, optional)", text: $profileFormatSort)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("sites-profile-format-sort")

                    HStack {
                        DSButton(title: "Save profile", icon: "square.and.arrow.down", style: .primary) {
                            let saved = viewModel.upsertSiteProfile(
                                domain: detectedDomain,
                                preset: profilePreset,
                                playlistMode: profilePlaylistMode,
                                subtitleLanguage: profileSubtitleLanguage,
                                preferredFormatSelector: profileFormatSelector,
                                preferredFormatSort: profileFormatSort
                            )
                            statusMessage = saved ? "Profile saved." : "Failed to save profile."
                        }
                        .accessibilityIdentifier("sites-profile-save")

                        DSButton(title: "Remove profile", icon: "trash", style: .secondary) {
                            let removed = viewModel.removeSiteProfile(domain: detectedDomain)
                            statusMessage = removed ? "Profile removed." : "Failed to remove profile."
                            loadProfileDraft(for: detectedDomain)
                        }
                        .accessibilityIdentifier("sites-profile-remove")
                        Spacer()
                    }

                    if let statusMessage {
                        Text(statusMessage)
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                    }
                } else {
                    DSHelperText(text: "Enter a URL and run preflight to edit per-site defaults.")
                }
            }

            DSSectionCard(title: "Supported Sites", subtitle: "Health hints derived from recent download outcomes") {
                HStack(spacing: DS.Spacing.xs) {
                    TextField("Search domain or health", text: $supportedSitesQuery)
                        .textFieldStyle(.roundedBorder)
                        .accessibilityIdentifier("sites-supported-search")
                    DSButton(title: "Open upstream list", icon: "safari", style: .secondary) {
                        viewModel.openSupportedSitesWebsite()
                    }
                    .accessibilityIdentifier("sites-supported-open-upstream")
                }

                let hints = viewModel.filteredSupportedSiteHealthHints(query: supportedSitesQuery)
                if hints.isEmpty {
                    DSHelperText(text: "No supported-site hints yet. Start downloads to build health signals.")
                } else {
                    LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(hints) { hint in
                            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                                HStack(spacing: DS.Spacing.xs) {
                                    if hint.isFavorite {
                                        Image(systemName: "star.fill")
                                            .foregroundStyle(DS.Colors.warning)
                                    }
                                    Text(hint.domain)
                                        .font(DS.Typography.caption)
                                    Spacer()
                                    DSBadge(text: hint.status.title, color: healthColor(for: hint.status))
                                }
                                Text(healthSummary(for: hint))
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(DS.Colors.secondaryText)
                            }
                            .padding(.vertical, DS.Spacing.xxs)
                            .accessibilityIdentifier("sites-supported-\(sanitizedIdentifier(for: hint.domain))")
                        }
                    }
                }
            }

            DSSectionCard(title: "Saved Profiles", subtitle: "Current persisted per-site defaults") {
                if viewModel.siteProfiles.isEmpty {
                    DSHelperText(text: "No site profiles saved yet.")
                } else {
                    LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(viewModel.siteProfiles) { profile in
                            HStack {
                                Text(profile.domain)
                                    .font(DS.Typography.caption)
                                Spacer()
                                Text(profile.defaultPreset.title)
                                    .font(DS.Typography.caption)
                                    .foregroundStyle(DS.Colors.secondaryText)
                            }
                        }
                    }
                }
            }

            DSSectionCard(title: "Recent Domains", subtitle: "Derived from download history") {
                if viewModel.recentSiteDomains.isEmpty {
                    DSHelperText(text: "No recent domains yet.")
                } else {
                    LazyVStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        ForEach(viewModel.recentSiteDomains, id: \.self) { domain in
                            HStack {
                                Text(domain)
                                    .font(DS.Typography.caption)
                                Spacer()
                            }
                            .padding(.vertical, DS.Spacing.xxs)
                        }
                    }
                }
            }
        }
        .onAppear {
            if let detectedDomain {
                loadProfileDraft(for: detectedDomain)
            }
        }
        .onChange(of: detectedDomain) { _, newDomain in
            guard let newDomain else { return }
            loadProfileDraft(for: newDomain)
        }
    }

    private func loadProfileDraft(for domain: String) {
        if let profile = viewModel.siteProfiles.first(where: { $0.domain.caseInsensitiveCompare(domain) == .orderedSame }) {
            profilePreset = profile.defaultPreset
            profilePlaylistMode = profile.defaultPlaylistMode
            profileSubtitleLanguage = profile.defaultSubtitleLanguage ?? ""
            profileFormatSelector = profile.preferredFormatSelector ?? ""
            profileFormatSort = profile.preferredFormatSort ?? ""
            return
        }

        profilePreset = viewModel.selectedPreset
        profilePlaylistMode = viewModel.settingsStore.model.playlistMode
        profileSubtitleLanguage = viewModel.settingsStore.model.subtitleLanguage ?? ""
        profileFormatSelector = viewModel.settingsStore.model.customFormatSelector ?? ""
        profileFormatSort = viewModel.settingsStore.model.customFormatSort ?? ""
    }

    @ViewBuilder
    private func capabilityRows(capabilities: SiteCapabilitySnapshot) -> some View {
        let rows: [(String, Bool)] = [
            ("Formats", capabilities.hasFormats),
            ("Separate AV", capabilities.hasSeparateAV),
            ("Subtitles", capabilities.hasSubtitles || capabilities.hasAutoCaptions),
            ("Chapters", capabilities.hasChapters),
            ("Thumbnails", capabilities.hasThumbnails),
            ("Playlist", capabilities.isPlaylistDetected),
            ("Live", capabilities.isLive),
            ("Auth likely required", capabilities.authLikelyRequired)
        ]

        VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
            ForEach(rows, id: \.0) { row in
                HStack {
                    Image(systemName: row.1 ? "checkmark.circle.fill" : "xmark.circle")
                        .foregroundStyle(row.1 ? DS.Colors.success : DS.Colors.secondaryText)
                    Text(row.0)
                        .font(DS.Typography.caption)
                    Spacer()
                }
            }
        }
        .padding(.top, DS.Spacing.xs)
    }

    private func healthColor(for status: SiteHealthStatus) -> Color {
        switch status {
        case .healthy:
            return DS.Colors.success
        case .degraded:
            return DS.Colors.warning
        case .failing:
            return DS.Colors.danger
        case .unknown:
            return DS.Colors.secondaryText
        }
    }

    private func healthSummary(for hint: SupportedSiteHealthHint) -> String {
        let successPercent = Int((hint.successRate * 100).rounded())
        return "runs \(hint.totalRuns) | success \(hint.successfulRuns) | failed \(hint.failedRuns) | canceled \(hint.canceledRuns) | success rate \(successPercent)%"
    }

    private func sanitizedIdentifier(for domain: String) -> String {
        domain
            .lowercased()
            .replacingOccurrences(of: "[^a-z0-9]+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }
}
