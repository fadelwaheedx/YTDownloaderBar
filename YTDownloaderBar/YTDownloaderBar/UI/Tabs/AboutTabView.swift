import SwiftUI

struct AboutTabView: View {
    @ObservedObject var viewModel: AppViewModel

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        DSSectionCard(title: "About YT Downloader", subtitle: appVersion, icon: "info.circle.fill") {
            VStack(alignment: .leading, spacing: DS.Spacing.md) {
                Text("Menu bar downloader powered by yt-dlp.")
                    .font(DS.Typography.body)
                    .accessibilityIdentifier("about-summary-text")
                
                DSHelperText(text: "This app runs as a macOS agent and focuses on deterministic playlist workflows, diagnostics, and accessibility.")
                
                DSHelperText(text: "Site support is provided by upstream yt-dlp extractors and may break when websites change.")
                
                HStack(spacing: DS.Spacing.md) {
                    DSButton(title: "yt-dlp Repo", icon: "book.fill", style: .secondary) {
                        viewModel.openYtDlpRepositoryWebsite()
                    }
                    .accessibilityIdentifier("about-open-install-guide")
                    
                    DSButton(title: "Dependencies", icon: "arrow.triangle.2.circlepath", style: .secondary) {
                        viewModel.openYtDlpDependenciesWebsite()
                    }
                    .accessibilityIdentifier("about-open-ytdlp-dependencies")
                    
                    DSButton(title: "Supported Sites", icon: "network", style: .secondary) {
                        viewModel.openSupportedSitesWebsite()
                    }
                    .accessibilityIdentifier("about-open-supported-sites")
                }
                .padding(.top, DS.Spacing.xs)
            }
        }
        .accessibilityIdentifier("about-card")
    }
}
