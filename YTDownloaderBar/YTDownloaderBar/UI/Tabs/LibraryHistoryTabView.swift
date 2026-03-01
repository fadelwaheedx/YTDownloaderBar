import SwiftUI

struct LibraryHistoryTabView: View {
    @ObservedObject var viewModel: AppViewModel
    @State private var query = ""
    @State private var statusFilter: HistoryStatusFilter = .all
    @State private var siteQuery = ""
    @State private var dateScope: HistoryDateScope = .all

    private var filteredEntries: [DownloadHistoryEntry] {
        viewModel.filteredHistoryEntries(
            query: query,
            status: statusFilter,
            siteQuery: siteQuery,
            dateScope: dateScope
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            DSSectionCard(title: "Library / History", subtitle: "Recent jobs, outcomes, and rerun actions") {
                HStack {
                    TextField("Search history", text: $query)
                        .accessibilityValue(query)
                        .accessibilityIdentifier("history-search")
                    TextField("Site filter", text: $siteQuery)
                        .accessibilityValue(siteQuery)
                        .accessibilityIdentifier("history-site-filter")
                    Button("Clear history") {
                        viewModel.clearHistory()
                    }
                    .disabled(viewModel.historyEntries.isEmpty)
                    .accessibilityIdentifier("history-clear")
                    Button("Export CSV…") {
                        _ = viewModel.exportHistoryCSVViaPanel(entries: filteredEntries)
                    }
                    .disabled(filteredEntries.isEmpty)
                    .accessibilityIdentifier("history-export-csv")
                }
                HStack {
                    Picker("Status", selection: $statusFilter) {
                        ForEach(HistoryStatusFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("history-status-filter")
                    Picker("Date", selection: $dateScope) {
                        ForEach(HistoryDateScope.allCases) { scope in
                            Text(scope.title).tag(scope)
                        }
                    }
                    .accessibilityIdentifier("history-date-filter")
                }
                DSHelperText(text: "History keeps final state, source URL, output folder, and redacted command summary.")
            }

            DSSectionCard(title: "Entries", subtitle: "\(filteredEntries.count) shown") {
                if filteredEntries.isEmpty {
                    DSHelperText(text: "No history entries yet.")
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: DS.Spacing.sm) {
                            ForEach(filteredEntries) { entry in
                                if ABTestingService.shared.isEnabled(.experimentalHistoryUI) {
                                    compactHistoryRow(entry)
                                } else {
                                    standardHistoryRow(entry)
                                }
                            }
                        }
                    }
                    .frame(minHeight: 120)
                    .accessibilityIdentifier("history-list")
                }
            }
        }
    }

    private func standardHistoryRow(_ entry: DownloadHistoryEntry) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                DSBadge(
                    text: LibraryHistoryPresentation.statusLabel(entry.lifecycleState),
                    color: LibraryHistoryPresentation.statusColor(entry.lifecycleState)
                )
                Text(entry.sourceURL)
                    .font(DS.Typography.caption)
                    .lineLimit(1)
                Spacer()
                Text(entry.finishedAt, style: .time)
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
            }

            Text(LibraryHistoryPresentation.subtitlePath(for: entry))
                .font(DS.Typography.caption)
                .foregroundStyle(DS.Colors.secondaryText)
                .lineLimit(1)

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
                .disabled(!LibraryHistoryPresentation.hasCopyableCommand(entry))
                .accessibilityIdentifier("history-copy-command-\(entry.id.uuidString)")
                Spacer()
            }
        }
        .padding(DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground)
        )
        .onAppear {
            if entry == filteredEntries.last && query.isEmpty {
                viewModel.loadMoreHistory()
            }
        }
    }

    private func compactHistoryRow(_ entry: DownloadHistoryEntry) -> some View {
        HStack(spacing: DS.Spacing.sm) {
            Circle()
                .fill(LibraryHistoryPresentation.statusColor(entry.lifecycleState))
                .frame(width: 8, height: 8)
            
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.sourceURL)
                    .font(DS.Typography.body)
                    .lineLimit(1)
                Text(LibraryHistoryPresentation.subtitlePath(for: entry))
                    .font(DS.Typography.caption)
                    .foregroundStyle(DS.Colors.secondaryText)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Menu {
                Button("Reveal in Finder") { viewModel.revealHistoryItem(entry) }
                Button("Redownload") { viewModel.redownloadHistoryItem(entry) }
                Button("Copy Command") { viewModel.copyHistoryCommand(entry) }
                    .disabled(!LibraryHistoryPresentation.hasCopyableCommand(entry))
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(DS.Colors.secondaryText)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
        }
        .padding(.vertical, DS.Spacing.xxs)
        .padding(.horizontal, DS.Spacing.xs)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.sm)
                .fill(DS.Colors.secondaryBackground.opacity(0.5))
        )
        .onAppear {
            if entry == filteredEntries.last && query.isEmpty {
                viewModel.loadMoreHistory()
            }
        }
    }
}
