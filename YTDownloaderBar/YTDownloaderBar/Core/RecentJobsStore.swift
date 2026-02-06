import Foundation

final class RecentJobsStore {
    private let maxItems: Int
    private let url: URL

    init(maxItems: Int = 20) {
        self.maxItems = maxItems
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.url = dir.appendingPathComponent("recent_jobs.json")
    }

    func load() -> [DownloadJob] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([DownloadJob].self, from: data)) ?? []
    }

    func append(_ job: DownloadJob) {
        var items = load()
        items.removeAll { $0.id == job.id }
        items.insert(job, at: 0)
        if items.count > maxItems { items = Array(items.prefix(maxItems)) }
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: url)
        }
    }
}
