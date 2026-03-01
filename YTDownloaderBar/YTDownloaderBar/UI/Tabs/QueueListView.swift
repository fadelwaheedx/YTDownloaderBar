import SwiftUI

struct QueueListView: View {
    @ObservedObject var viewModel: AppViewModel
    var onOpenDetails: (UUID) -> Void
    
    var body: some View {
        DSSectionCard(title: "Queue", subtitle: "Per-link run states and retry controls", icon: "list.bullet") {
            HStack(spacing: DS.Spacing.sm) {
                DSBadge(text: "\(viewModel.queueReadyCount) queued", color: DS.Colors.primaryAccent, style: .filled)
                DSBadge(text: "\(viewModel.queueRunningCount) active", color: DS.Colors.warning, style: .filled)
                if viewModel.queueFailedCount > 0 {
                    DSBadge(text: "\(viewModel.queueFailedCount) failed", color: DS.Colors.danger, style: .filled)
                }
                if viewModel.isQueuePaused {
                    DSBadge(text: "paused", color: DS.Colors.warning)
                }
                Spacer()
                
                queueControls
            }
            DSHelperText(text: "Queue runs one item at a time for deterministic recovery. Playlist parallelism is controlled inside each job.")
            if let scheduleMessage = viewModel.queueSchedulingStatusMessage {
                DSHelperText(text: scheduleMessage)
            }

            if viewModel.queueItems.isEmpty {
                DSHelperText(text: "No queued links yet.")
            } else {
                itemsList
            }
        }
    }
    
    private var queueControls: some View {
        HStack(spacing: DS.Spacing.sm) {
            if viewModel.isQueuePaused {
                DSButton(title: "Resume queue", icon: "play.fill", style: .secondary) {
                    viewModel.resumeQueue()
                }
                .accessibilityIdentifier("queue-resume")
            } else if viewModel.queueRunningCount > 0 {
                DSButton(title: "Pause after current", icon: "pause.fill", style: .secondary) {
                    viewModel.pauseAfterCurrent()
                }
                .accessibilityIdentifier("queue-pause-after-current")
            }
            DSButton(title: "Retry all failed", icon: "arrow.clockwise", style: .secondary) {
                viewModel.retryAllFailed()
            }
            .disabled(viewModel.queueFailedCount == 0)
            .accessibilityIdentifier("queue-retry-all")
        }
    }
    
    private var itemsList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                ForEach(viewModel.queueItems) { item in
                    QueueItemRow(item: item, viewModel: viewModel, onOpenDetails: onOpenDetails)
                }
            }
            .padding(DS.Spacing.xs)
        }
        .frame(minHeight: 80, maxHeight: 190)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground)
        )
        .accessibilityIdentifier("queue-list")
    }
}

struct QueueItemRow: View {
    let item: QueueItem
    @ObservedObject var viewModel: AppViewModel
    var onOpenDetails: (UUID) -> Void
    
    var body: some View {
        HStack(spacing: DS.Spacing.xs) {
            DSBadge(text: queueLabel(item.state), color: queueColor(item.state))
            Text(item.url)
                .font(DS.Typography.caption)
                .lineLimit(1)
            Spacer()
            
            rowActions
            
            DSButton(title: "Details", icon: "info.circle", style: .link) {
                onOpenDetails(item.id)
            }
            .accessibilityIdentifier("queue-details-\(item.id.uuidString)")
            
            DSButton(title: "Remove", icon: "trash", style: .link) {
                viewModel.removeQueueItem(item.id)
            }
            .accessibilityIdentifier("queue-remove-\(item.id.uuidString)")
        }
        
        if let message = item.lastErrorMessage, !message.isEmpty {
            Text(message)
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .padding(.leading, DS.Spacing.lg)
        }
    }
    
    @ViewBuilder
    private var rowActions: some View {
        if item.state == .failed || item.state == .canceled {
            DSButton(title: "Retry", icon: "arrow.clockwise", style: .link) {
                viewModel.retryQueueItem(item.id)
            }
            .accessibilityIdentifier("queue-retry-\(item.id.uuidString)")
        } else if item.state == .running {
            DSButton(title: "Pause", icon: "pause", style: .link) {
                viewModel.pauseQueueItem(item.id)
            }
            .accessibilityIdentifier("queue-pause-\(item.id.uuidString)")
        } else if item.state == .paused {
            DSButton(title: "Resume", icon: "play", style: .link) {
                viewModel.resumeQueueItem(item.id)
            }
            .accessibilityIdentifier("queue-resume-\(item.id.uuidString)")
        } else if item.state == .success {
            DSButton(title: "Reveal", icon: "magnifyingglass", style: .link) {
                viewModel.openFolderForQueueItem(item.id)
            }
        }
    }
    
    private func queueColor(_ state: QueueItemState) -> Color {
        switch state {
        case .queued: return DS.Colors.primaryAccent
        case .running, .paused, .canceling: return DS.Colors.warning
        case .success: return DS.Colors.success
        case .failed: return DS.Colors.danger
        case .canceled: return DS.Colors.secondaryText
        }
    }

    private func queueLabel(_ state: QueueItemState) -> String {
        switch state {
        case .queued: return "Queued"
        case .running: return "Running"
        case .paused: return "Paused"
        case .canceling: return "Canceling"
        case .success: return "Done"
        case .failed: return "Failed"
        case .canceled: return "Canceled"
        }
    }
}
