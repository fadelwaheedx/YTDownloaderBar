import Foundation

final class RecentJobsStore {
    private let maxItems: Int
    private let url: URL

    init(maxItems: Int = 20, fileURL: URL? = nil) {
        self.maxItems = maxItems
        if let fileURL {
            self.url = fileURL
            try? FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let dir = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            // v2 path intentionally ignores legacy queue/history payloads for clean-reset migration.
            self.url = dir.appendingPathComponent("recent_jobs_v2.json")
        }
    }

    func load() -> [DownloadJob] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let items = (try? JSONDecoder().decode([DownloadJob].self, from: data)) ?? []
        return items.map { redactForStorageIfNeeded($0) }
    }

    func append(_ job: DownloadJob) {
        let persistedJob = redactForStorageIfNeeded(job)
        var items = load()
        items.removeAll { $0.id == persistedJob.id }
        items.insert(persistedJob, at: 0)
        if items.count > maxItems { items = Array(items.prefix(maxItems)) }
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url)
        }
    }

    private func redactForStorageIfNeeded(_ job: DownloadJob) -> DownloadJob {
        guard job.hidePersonalInformation else { return job }
        var redacted = job
        redacted.urls = ["<redacted>"]
        redacted.outputFolder = "<redacted>"
        redacted.cookiesFilePath = nil
        return redacted
    }
}
