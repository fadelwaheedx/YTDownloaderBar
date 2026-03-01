import Foundation

enum SiteHealthStatus: String, Codable, CaseIterable {
    case healthy
    case degraded
    case failing
    case unknown

    var title: String {
        rawValue.capitalized
    }

    var severityRank: Int {
        switch self {
        case .failing:
            return 0
        case .degraded:
            return 1
        case .unknown:
            return 2
        case .healthy:
            return 3
        }
    }
}

struct SupportedSiteHealthHint: Identifiable, Equatable {
    let domain: String
    let status: SiteHealthStatus
    let totalRuns: Int
    let successfulRuns: Int
    let failedRuns: Int
    let canceledRuns: Int
    let successRate: Double
    let lastFinishedAt: Date
    let isFavorite: Bool

    var id: String { domain }
}

protocol SiteHealthHinting {
    func deriveHints(
        from entries: [DownloadHistoryEntry],
        favoriteDomains: Set<String>
    ) -> [SupportedSiteHealthHint]
}

final class SiteHealthHintService: SiteHealthHinting {
    private struct DomainAccumulator {
        var totalRuns: Int = 0
        var successfulRuns: Int = 0
        var failedRuns: Int = 0
        var canceledRuns: Int = 0
        var lastFinishedAt: Date = .distantPast

        mutating func include(_ entry: DownloadHistoryEntry) {
            totalRuns += 1
            if entry.finishedAt > lastFinishedAt {
                lastFinishedAt = entry.finishedAt
            }
            switch entry.lifecycleState {
            case .completed:
                successfulRuns += 1
            case .failed:
                failedRuns += 1
            case .canceled, .blocked:
                canceledRuns += 1
            default:
                break
            }
        }

        var evaluatedRuns: Int {
            successfulRuns + failedRuns
        }

        var successRate: Double {
            guard evaluatedRuns > 0 else { return 0 }
            return Double(successfulRuns) / Double(evaluatedRuns)
        }
    }

    private let minimumSignalRuns: Int

    init(minimumSignalRuns: Int = 2) {
        self.minimumSignalRuns = max(1, minimumSignalRuns)
    }

    func deriveHints(
        from entries: [DownloadHistoryEntry],
        favoriteDomains: Set<String>
    ) -> [SupportedSiteHealthHint] {
        var grouped: [String: DomainAccumulator] = [:]
        for entry in entries {
            guard let domain = normalizedDomain(fromURLString: entry.sourceURL) else { continue }
            var accumulator = grouped[domain] ?? DomainAccumulator()
            accumulator.include(entry)
            grouped[domain] = accumulator
        }

        let favorites = Set(
            favoriteDomains.compactMap { normalizedDomainToken($0) }
        )

        var hints: [SupportedSiteHealthHint] = []
        hints.reserveCapacity(grouped.count)

        for (domain, stats) in grouped {
            hints.append(
                SupportedSiteHealthHint(
                    domain: domain,
                    status: classify(stats),
                    totalRuns: stats.totalRuns,
                    successfulRuns: stats.successfulRuns,
                    failedRuns: stats.failedRuns,
                    canceledRuns: stats.canceledRuns,
                    successRate: stats.successRate,
                    lastFinishedAt: stats.lastFinishedAt,
                    isFavorite: favorites.contains(domain)
                )
            )
        }

        return hints.sorted { lhs, rhs in
            if lhs.isFavorite != rhs.isFavorite {
                return lhs.isFavorite && !rhs.isFavorite
            }
            if lhs.status.severityRank != rhs.status.severityRank {
                return lhs.status.severityRank < rhs.status.severityRank
            }
            if lhs.lastFinishedAt != rhs.lastFinishedAt {
                return lhs.lastFinishedAt > rhs.lastFinishedAt
            }
            return lhs.domain.localizedCaseInsensitiveCompare(rhs.domain) == .orderedAscending
        }
    }

    private func classify(_ stats: DomainAccumulator) -> SiteHealthStatus {
        guard stats.evaluatedRuns > 0 else {
            return .unknown
        }
        if stats.failedRuns == 0 {
            return .healthy
        }
        if stats.evaluatedRuns < minimumSignalRuns {
            return .degraded
        }
        if stats.successRate < 0.40 {
            return .failing
        }
        if stats.successRate < 0.75 {
            return .degraded
        }
        return .healthy
    }

    private func normalizedDomain(fromURLString rawURL: String) -> String? {
        guard let host = URLComponents(string: rawURL)?.host else { return nil }
        return normalizedDomainToken(host)
    }

    private func normalizedDomainToken(_ raw: String) -> String? {
        let normalized = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
        return normalized.isEmpty ? nil : normalized
    }
}
