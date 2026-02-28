import Foundation

struct SiteProfile: Codable, Equatable, Identifiable {
    var domain: String
    var defaultPreset: SmartPreset
    var defaultPlaylistMode: PlaylistMode
    var defaultSubtitleLanguage: String?
    var preferredFormatSelector: String?
    var preferredFormatSort: String?
    var updatedAt: Date

    var id: String { domain }
}

final class SiteProfileStore {
    private let fileURL: URL
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.site-profile-store")

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            let directory = appSupport
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("sites", isDirectory: true)
            self.fileURL = directory.appendingPathComponent("site-profiles-v1.json")
        }

        encoder.outputFormatting = [.withoutEscapingSlashes, .prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601

        try? FileManager.default.createDirectory(
            at: self.fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
    }

    func loadAll() -> [SiteProfile] {
        queue.sync {
            loadUnlocked()
                .sorted { $0.domain.localizedCaseInsensitiveCompare($1.domain) == .orderedAscending }
        }
    }

    func profile(forDomain domain: String) -> SiteProfile? {
        let normalized = normalizeDomain(domain)
        return queue.sync {
            loadUnlocked().first(where: { normalizeDomain($0.domain) == normalized })
        }
    }

    @discardableResult
    func upsert(_ profile: SiteProfile) -> Bool {
        let normalizedDomain = normalizeDomain(profile.domain)
        guard !normalizedDomain.isEmpty else { return false }
        return queue.sync {
            var entries = loadUnlocked()
            entries.removeAll { normalizeDomain($0.domain) == normalizedDomain }
            var normalized = profile
            normalized.domain = normalizedDomain
            normalized.updatedAt = Date()
            entries.append(normalized)
            return persistUnlocked(entries)
        }
    }

    @discardableResult
    func remove(domain: String) -> Bool {
        let normalized = normalizeDomain(domain)
        guard !normalized.isEmpty else { return false }
        return queue.sync {
            var entries = loadUnlocked()
            let before = entries.count
            entries.removeAll { normalizeDomain($0.domain) == normalized }
            if entries.count == before {
                return true
            }
            return persistUnlocked(entries)
        }
    }

    @discardableResult
    func clear() -> Bool {
        queue.sync {
            persistUnlocked([])
        }
    }

    private func loadUnlocked() -> [SiteProfile] {
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return [] }
        return (try? decoder.decode([SiteProfile].self, from: data)) ?? []
    }

    private func persistUnlocked(_ profiles: [SiteProfile]) -> Bool {
        do {
            let data = try encoder.encode(profiles)
            try data.write(to: fileURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    private func normalizeDomain(_ raw: String) -> String {
        raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }
}
