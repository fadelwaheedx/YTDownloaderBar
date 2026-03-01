import Foundation

struct QueueTemplate: Codable, Equatable, Identifiable {
    let id: UUID
    var name: String
    var maxConcurrentDownloads: Int
    var connectionsCount: Int
    var bandwidthLimitKBps: Int
    var rememberOnResume: Bool
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        maxConcurrentDownloads: Int,
        connectionsCount: Int,
        bandwidthLimitKBps: Int,
        rememberOnResume: Bool,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.maxConcurrentDownloads = max(1, min(4, maxConcurrentDownloads))
        self.connectionsCount = max(1, min(8, connectionsCount))
        self.bandwidthLimitKBps = max(0, bandwidthLimitKBps)
        self.rememberOnResume = rememberOnResume
        self.updatedAt = updatedAt
    }
}

struct QueueSchedulePolicy: Codable, Equatable {
    var enabled: Bool
    var startHour: Int
    var endHour: Int
    var allowedWeekdays: [Int]
    var selectedTemplateID: UUID?

    static let `default` = QueueSchedulePolicy(
        enabled: false,
        startHour: 0,
        endHour: 24,
        allowedWeekdays: Array(1...7),
        selectedTemplateID: nil
    )

    func isActive(
        at date: Date,
        calendar: Calendar = Calendar.current
    ) -> Bool {
        guard enabled else { return true }
        let normalizedWeekdays = Set(
            allowedWeekdays
                .filter { (1...7).contains($0) }
        )
        guard !normalizedWeekdays.isEmpty else { return false }

        let weekday = calendar.component(.weekday, from: date)
        guard normalizedWeekdays.contains(weekday) else { return false }

        let hour = calendar.component(.hour, from: date)
        let start = max(0, min(23, startHour))
        let end = max(0, min(24, endHour))
        if start == end {
            return true
        }
        if start < end {
            return hour >= start && hour < end
        }
        // Overnight window (e.g., 22 -> 6).
        return hour >= start || hour < end
    }
}

struct QueuePlanningState: Codable, Equatable {
    var templates: [QueueTemplate]
    var schedulePolicy: QueueSchedulePolicy

    static let `default` = QueuePlanningState(
        templates: [],
        schedulePolicy: .default
    )
}

final class QueuePlanningStore {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.queue-planning-store")

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            let directory = appSupport
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("queue", isDirectory: true)
            self.fileURL = directory.appendingPathComponent("queue-planning-v1.json")
        }
        encoder.outputFormatting = [.withoutEscapingSlashes, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
        try? FileManager.default.createDirectory(
            at: self.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    func load() -> QueuePlanningState {
        queue.sync {
            loadUnlocked()
        }
    }

    @discardableResult
    func save(_ state: QueuePlanningState) -> Bool {
        queue.sync {
            persistUnlocked(state.normalized())
        }
    }

    private func loadUnlocked() -> QueuePlanningState {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else {
            return .default
        }
        return ((try? decoder.decode(QueuePlanningState.self, from: data)) ?? .default).normalized()
    }

    private func persistUnlocked(_ state: QueuePlanningState) -> Bool {
        do {
            let data = try encoder.encode(state.normalized())
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

private extension QueuePlanningState {
    func normalized() -> QueuePlanningState {
        let normalizedTemplates = templates
            .map {
                QueueTemplate(
                    id: $0.id,
                    name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines),
                    maxConcurrentDownloads: $0.maxConcurrentDownloads,
                    connectionsCount: $0.connectionsCount,
                    bandwidthLimitKBps: $0.bandwidthLimitKBps,
                    rememberOnResume: $0.rememberOnResume,
                    updatedAt: $0.updatedAt
                )
            }
            .filter { !$0.name.isEmpty }
            .sorted { lhs, rhs in
                if lhs.updatedAt != rhs.updatedAt {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        var policy = schedulePolicy
        policy.startHour = max(0, min(23, policy.startHour))
        policy.endHour = max(0, min(24, policy.endHour))
        let weekdays = policy.allowedWeekdays.filter { (1...7).contains($0) }
        policy.allowedWeekdays = weekdays.isEmpty ? Array(1...7) : Array(Set(weekdays)).sorted()
        if let selectedTemplateID = policy.selectedTemplateID,
           !normalizedTemplates.contains(where: { $0.id == selectedTemplateID }) {
            policy.selectedTemplateID = nil
        }
        return QueuePlanningState(templates: normalizedTemplates, schedulePolicy: policy)
    }
}
