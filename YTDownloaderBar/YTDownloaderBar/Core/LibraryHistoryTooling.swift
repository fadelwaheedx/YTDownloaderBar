import Foundation

enum HistoryStatusFilter: String, CaseIterable, Identifiable {
    case all
    case completed
    case failed
    case canceled
    case blocked

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return "All"
        case .completed:
            return "Completed"
        case .failed:
            return "Failed"
        case .canceled:
            return "Canceled"
        case .blocked:
            return "Blocked"
        }
    }

    func matches(_ state: DownloadJobLifecycleState) -> Bool {
        switch self {
        case .all:
            return true
        case .completed:
            return state == .completed
        case .failed:
            return state == .failed
        case .canceled:
            return state == .canceled
        case .blocked:
            return state == .blocked
        }
    }
}

enum HistoryDateScope: String, CaseIterable, Identifiable {
    case all
    case day
    case week
    case month

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all:
            return "All time"
        case .day:
            return "24h"
        case .week:
            return "7d"
        case .month:
            return "30d"
        }
    }

    func includes(_ date: Date, now: Date) -> Bool {
        switch self {
        case .all:
            return true
        case .day:
            return date >= now.addingTimeInterval(-24 * 60 * 60)
        case .week:
            return date >= now.addingTimeInterval(-7 * 24 * 60 * 60)
        case .month:
            return date >= now.addingTimeInterval(-30 * 24 * 60 * 60)
        }
    }
}
