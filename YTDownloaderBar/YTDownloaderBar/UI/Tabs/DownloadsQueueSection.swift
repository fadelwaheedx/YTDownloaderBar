import SwiftUI

struct DownloadsQueueSection: View {
    @ObservedObject var viewModel: AppViewModel
    let onOpenDetails: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            VStack(alignment: .leading, spacing: DS.Spacing.xxs) {
                Text("Live Queue")
                    .font(DS.Typography.sectionTitle)
                Text("Current work and retries")
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
            }
            
            QueueListView(viewModel: viewModel, onOpenDetails: onOpenDetails)
        }
    }
}
