import SwiftUI

enum LibraryHistoryPresentation {
    static func statusLabel(_ state: DownloadJobLifecycleState) -> String {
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

    static func statusColor(_ state: DownloadJobLifecycleState) -> Color {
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

    static func subtitlePath(for entry: DownloadHistoryEntry) -> String {
        if let finalFilePath = entry.finalFilePath, !finalFilePath.isEmpty {
            return finalFilePath
        }
        return entry.outputFolder
    }

    static func hasCopyableCommand(_ entry: DownloadHistoryEntry) -> Bool {
        guard let command = entry.commandSummary else { return false }
        return !command.isEmpty
    }
}
