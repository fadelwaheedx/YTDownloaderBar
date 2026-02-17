import SwiftUI

struct SitesProfilesTabView: View {
    @ObservedObject var viewModel: AppViewModel

    var body: some View {
        let settings = $viewModel.settingsStore.model
        let capabilities = viewModel.siteCapabilities

        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Sites & Profiles", subtitle: "Detected site capabilities and default profile hints") {
                HStack {
                    VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                        Text("Detected site: \(capabilities.siteName ?? "Unknown")")
                            .font(DS.Typography.sectionTitle)
                        Text("Extractor: \(capabilities.extractorKey ?? "Unknown")")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                        Text("Domain: \(capabilities.domain ?? "Unknown")")
                            .font(DS.Typography.caption)
                            .foregroundStyle(DS.Colors.secondaryText)
                    }
                    Spacer()
                    DSBadge(text: capabilities.confidence.rawValue.capitalized, color: capabilities.confidence == .high ? DS.Colors.success : DS.Colors.warning)
                }
                capabilityRows(capabilities: capabilities)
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
                                Button("Allow in Strict") {
                                    var policy = settings.safetyPolicy.wrappedValue
                                    if !policy.allowlistDomains.contains(where: { $0.caseInsensitiveCompare(domain) == .orderedSame }) {
                                        policy.allowlistDomains.append(domain)
                                        settings.safetyPolicy.wrappedValue = policy
                                    }
                                }
                                .buttonStyle(.borderless)
                            }
                            .padding(.vertical, DS.Spacing.xxs)
                        }
                    }
                }
            }
        }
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
}
