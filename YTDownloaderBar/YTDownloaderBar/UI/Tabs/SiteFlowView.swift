import SwiftUI

struct SiteFlowView: View {
    @ObservedObject var viewModel: AppViewModel
    
    var body: some View {
        let cap = viewModel.siteCapabilities
        let visibility = viewModel.panelVisibility(
            showAdvanced: false, // Default context
            showAuthAdvanced: false,
            forcePlaylistUI: false
        )
        
        DSSectionCard(title: "Site & Flow", subtitle: "Detected capabilities and what will happen", icon: "globe") {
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
                        color: cap.confidence == .high ? DS.Colors.success : DS.Colors.warning,
                        style: .filled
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
                playlistWarningView(warning: warning)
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
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Detected Capabilities")
        }
    }
    
    private func playlistWarningView(warning: String) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            DSBadge(text: warning, color: DS.Colors.warning, style: .filled)
                .accessibilityIdentifier("large-playlist-warning")
            HStack {
                DSButton(title: "Download All", icon: "tray.and.arrow.down", style: .primary) {
                    viewModel.confirmLargePlaylistDownload()
                }
                .accessibilityIdentifier("confirm-large-playlist")
                
                DSButton(title: "Use Range", icon: "arrow.left.and.right", style: .secondary) {
                    var model = viewModel.settingsStore.model
                    model.playlistMode = .range
                    model.playlistStart = model.playlistStart ?? 1
                    viewModel.settingsStore.model = model
                }
                .accessibilityIdentifier("large-playlist-use-range")
                Spacer()
            }
        }
    }
}
