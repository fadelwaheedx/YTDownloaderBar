import SwiftUI
import AppKit

struct AboutTabView: View {
    @ObservedObject var viewModel: AppViewModel

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "Version \(version) (\(build))"
    }

    var body: some View {
        DSSectionCard(title: "About YT Downloader", subtitle: appVersion) {
            VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                Text("Menu bar downloader powered by yt-dlp.")
                DSHelperText(text: "This app runs as a macOS agent and focuses on deterministic playlist workflows, diagnostics, and accessibility.")
                DSHelperText(text: "Site support is provided by upstream yt-dlp extractors and may break when websites change.")
                HStack {
                    Button("Open install guide") {
                        viewModel.openBrewWebsite()
                    }
                    Button("Open yt-dlp dependencies") {
                        NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp?tab=readme-ov-file#dependencies")!)
                    }
                    Button("Open supported sites") {
                        NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md")!)
                    }
                }
            }
        }
    }
}
