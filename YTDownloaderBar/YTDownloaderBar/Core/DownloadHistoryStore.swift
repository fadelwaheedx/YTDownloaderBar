import Foundation

struct DownloadHistoryEntry: Codable, Equatable, Identifiable {
    let id: UUID
    let createdAt: Date
    let finishedAt: Date
    let sourceURL: String
    let outputFolder: String
    let finalFilePath: String?
    let lifecycleState: DownloadJobLifecycleState
    let errorMessage: String?
    let commandSummary: String?
    let durationSeconds: TimeInterval?
    let fileSizeBytes: Int64?
}

final class DownloadHistoryStore {
    private let maxItems: Int
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.history-store")

    init(maxItems: Int = 500, fileURL: URL? = nil) {
        self.maxItems = max(1, maxItems)
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            let dir = appSupport
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("history", isDirectory: true)
            self.fileURL = dir.appendingPathComponent("download-history-v1.json")
        }
        self.encoder.outputFormatting = [.withoutEscapingSlashes]
        self.encoder.dateEncodingStrategy = .iso8601
        self.decoder.dateDecodingStrategy = .iso8601
        try? FileManager.default.createDirectory(
            at: self.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    func load() -> [DownloadHistoryEntry] {
        queue.sync {
            loadUnlocked()
        }
    }

    func loadPage(page: Int, pageSize: Int) -> [DownloadHistoryEntry] {
        queue.sync {
            let all = loadUnlocked()
            let startIndex = page * pageSize
            guard startIndex < all.count else { return [] }
            let endIndex = min(startIndex + pageSize, all.count)
            return Array(all[startIndex..<endIndex])
        }
    }

    @discardableResult
    func append(_ entry: DownloadHistoryEntry) -> Bool {
        queue.sync {
            var items = loadUnlocked()
            items.removeAll { $0.id == entry.id }
            items.insert(entry, at: 0)
            if items.count > maxItems {
                items = Array(items.prefix(maxItems))
            }
            return persistUnlocked(items)
        }
    }

    @discardableResult
    func clear() -> Bool {
        queue.sync {
            persistUnlocked([])
        }
    }

    private func loadUnlocked() -> [DownloadHistoryEntry] {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return [] }
        return (try? decoder.decode([DownloadHistoryEntry].self, from: data)) ?? []
    }

    private func persistUnlocked(_ entries: [DownloadHistoryEntry]) -> Bool {
        do {
            let data = try encoder.encode(entries)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}
