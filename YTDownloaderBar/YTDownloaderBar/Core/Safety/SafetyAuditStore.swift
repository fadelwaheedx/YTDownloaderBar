import Foundation

struct SafetyAuditEvent: Codable, Equatable, Identifiable {
    var id: UUID
    var timestamp: Date
    var mode: SafetyMode
    var decision: PolicyDecision
    var reasonCode: SafetyReasonCode
    var domain: String?
    var extractorKey: String?
    var overrideUsed: Bool
    var note: String?

    init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        mode: SafetyMode,
        decision: PolicyDecision,
        reasonCode: SafetyReasonCode,
        domain: String?,
        extractorKey: String?,
        overrideUsed: Bool,
        note: String?
    ) {
        self.id = id
        self.timestamp = timestamp
        self.mode = mode
        self.decision = decision
        self.reasonCode = reasonCode
        self.domain = domain
        self.extractorKey = extractorKey
        self.overrideUsed = overrideUsed
        self.note = note
    }
}

final class SafetyAuditStore {
    private let fileURL: URL
    private let maxEntries: Int
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.safety-audit")
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(fileURL: URL, maxEntries: Int = 500) {
        self.fileURL = fileURL
        self.maxEntries = max(1, maxEntries)
        self.encoder.outputFormatting = [.withoutEscapingSlashes]
        self.decoder.dateDecodingStrategy = .iso8601
        self.encoder.dateEncodingStrategy = .iso8601
        ensureParentDirectory()
    }

    convenience init(appName: String = "YTDownloaderBar") {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        let directory = appSupport
            .appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("safety", isDirectory: true)
        let fileURL = directory.appendingPathComponent("audit.json")
        self.init(fileURL: fileURL)
    }

    @discardableResult
    func append(_ event: SafetyAuditEvent) -> Bool {
        queue.sync {
            var entries = loadAllLocked()
            entries.append(event)
            if entries.count > maxEntries {
                entries.removeFirst(entries.count - maxEntries)
            }
            return saveAllLocked(entries)
        }
    }

    func recent(limit: Int = 50) -> [SafetyAuditEvent] {
        queue.sync {
            let entries = loadAllLocked()
            guard limit > 0 else { return [] }
            return Array(entries.suffix(limit))
        }
    }

    private func ensureParentDirectory() {
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    private func loadAllLocked() -> [SafetyAuditEvent] {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else {
            return []
        }
        return (try? decoder.decode([SafetyAuditEvent].self, from: data)) ?? []
    }

    private func saveAllLocked(_ entries: [SafetyAuditEvent]) -> Bool {
        do {
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
