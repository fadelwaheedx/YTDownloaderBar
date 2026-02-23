import SwiftUI

struct DownloadsInputSection: View {
    @ObservedObject var viewModel: AppViewModel
    @Binding var urlText: String

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("Input")
                    .font(DS.Typography.sectionTitle)
                Text("Paste links and trigger quick runs")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
            }
            
            QuickRunView(viewModel: viewModel, urlText: $urlText)
                .accessibilityLabel("Quick Run Input")
                .accessibilityHint("Paste URLs here to start downloading immediately.")
            
            SiteFlowView(viewModel: viewModel)
                .accessibilityLabel("Site Analysis Flow")
        }
    }
}
