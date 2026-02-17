import SwiftUI

struct LibraryHistoryTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var query = ""

    private var filteredEntries: [DownloadHistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return viewModel.historyEntries }
        let needle = trimmed.lowercased()
        return viewModel.historyEntries.filter { entry in
            entry.sourceURL.lowercased().contains(needle) ||
            entry.outputFolder.lowercased().contains(needle) ||
            (entry.finalFilePath?.lowercased().contains(needle) ?? false) ||
            (entry.errorMessage?.lowercased().contains(needle) ?? false)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Library / History", subtitle: "Recent jobs, outcomes, and rerun actions") {
                HStack {
                    TextField("Search history", text: $query)
                        .accessibilityIdentifier("history-search")
                    Button("Clear history") {
                        viewModel.clearHistory()
                    }
                    .disabled(viewModel.historyEntries.isEmpty)
                    .accessibilityIdentifier("history-clear")
                }
                DSHelperText(text: "History keeps final state, source URL, output folder, and redacted command summary.")
            }

            DSSectionCard(title: "Entries", subtitle: "\(filteredEntries.count) shown") {
                if filteredEntries.isEmpty {
                    DSHelperText(text: "No history entries yet.")
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            ForEach(filteredEntries) { entry in
                                VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                                    HStack(spacing: DS.Spacing.xs) {
                                        DSBadge(text: statusLabel(entry.lifecycleState), color: statusColor(entry.lifecycleState))
                                        Text(entry.sourceURL)
                                            .font(DS.Typography.caption)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(entry.finishedAt, style: .time)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                    }

                                    if let finalFilePath = entry.finalFilePath, !finalFilePath.isEmpty {
                                        Text(finalFilePath)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                            .lineLimit(1)
                                    } else {
                                        Text(entry.outputFolder)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.secondaryText)
                                            .lineLimit(1)
                                    }

                                    if let errorMessage = entry.errorMessage, !errorMessage.isEmpty {
                                        Text(errorMessage)
                                            .font(DS.Typography.caption)
                                            .foregroundStyle(DS.Colors.danger)
                                            .lineLimit(2)
                                    }

                                    HStack {
                                        Button("Reveal in Finder") {
                                            viewModel.revealHistoryItem(entry)
                                        }
                                        .accessibilityIdentifier("history-reveal-\(entry.id.uuidString)")
                                        Button("Redownload") {
                                            viewModel.redownloadHistoryItem(entry)
                                        }
                                        .accessibilityIdentifier("history-redownload-\(entry.id.uuidString)")
                                        Button("Copy command") {
                                            viewModel.copyHistoryCommand(entry)
                                        }
                                        .disabled((entry.commandSummary ?? "").isEmpty)
                                        .accessibilityIdentifier("history-copy-command-\(entry.id.uuidString)")
                                        Spacer()
                                    }
                                }
                                .padding(DS.Spacing.xs)
                                .background(
                                    RoundedRectangle(cornerRadius: DS.Radius.sm)
                                        .fill(DS.Colors.subtleBackground)
                                )
                            }
                        }
                    }
                    .frame(minHeight: 120)
                    .accessibilityIdentifier("history-list")
                }
            }
        }
    }

    private func statusLabel(_ state: DownloadJobLifecycleState) -> String {
        switch state {
        case .completed:
            return "Completed"
        case .failed:
            return "Failed"
        case .canceled:
            return "Canceled"
        case .blocked:
            return "Blocked"
        case .queued, .fetchingInfo, .preparing, .downloading, .postprocessing:
            return "In flight"
        }
    }

    private func statusColor(_ state: DownloadJobLifecycleState) -> Color {
        switch state {
        case .completed:
            return DS.Colors.success
        case .failed, .blocked:
            return DS.Colors.danger
        case .canceled:
            return DS.Colors.warning
        case .queued, .fetchingInfo, .preparing, .downloading, .postprocessing:
            return DS.Colors.primaryAccent
        }
    }
}
