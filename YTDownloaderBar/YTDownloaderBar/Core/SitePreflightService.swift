import Foundation
import Darwin

protocol SitePreflighting {
    func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot
}

final class SitePreflightService: SitePreflighting, @unchecked Sendable {
    private let timeoutSeconds: TimeInterval

    init(timeoutSeconds: TimeInterval = 8.0) {
        self.timeoutSeconds = timeoutSeconds
    }

    func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot {
        guard let ytDlpURL else {
            return heuristicSnapshot(for: url)
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: self.runProbe(url: url, ytDlpURL: ytDlpURL))
            }
        }
    }

    private func runProbe(url: String, ytDlpURL: URL) -> SiteCapabilitySnapshot {
        if let snapshot = runProbeOnce(url: url, ytDlpURL: ytDlpURL) {
            return snapshot
        }
        Thread.sleep(forTimeInterval: 0.2)
        if let snapshot = runProbeOnce(url: url, ytDlpURL: ytDlpURL) {
            return snapshot
        }
        return heuristicSnapshot(for: url)
    }

    private func runProbeOnce(url: String, ytDlpURL: URL) -> SiteCapabilitySnapshot? {
        let process = Process()
        process.executableURL = ytDlpURL
        process.arguments = ["--dump-single-json", "--skip-download", "--no-color", "--no-warnings", "--", url]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completion.signal() }

        do {
            try process.run()
        } catch {
            return nil
        }

        let timedOut = completion.wait(timeout: .now() + timeoutSeconds) == .timedOut
        if timedOut {
            process.terminate()
            let terminatedGracefully = completion.wait(timeout: .now() + 0.5) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.terminationHandler = nil
        if process.isRunning {
            process.waitUntilExit()
        }

        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        guard !data.isEmpty else {
            return nil
        }
        return parseSnapshot(data: data, fallbackURL: url)
    }

    private func parseSnapshot(data: Data, fallbackURL: String) -> SiteCapabilitySnapshot? {
        let object: [String: Any]
        if let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            object = parsed
        } else if
            let text = String(data: data, encoding: .utf8),
            let parsed = parseLastJSONObject(from: text)
        {
            object = parsed
        } else {
            return nil
        }

        let formats = (object["formats"] as? [[String: Any]]) ?? []
        let subtitles = (object["subtitles"] as? [String: Any]) ?? [:]
        let autoCaptions = (object["automatic_captions"] as? [String: Any]) ?? [:]
        let chapters = (object["chapters"] as? [[String: Any]]) ?? []
        let thumbnails = (object["thumbnails"] as? [[String: Any]]) ?? []
        let entries = (object["entries"] as? [[String: Any]]) ?? []
        let tags = (object["tags"] as? [String]) ?? []
        let title = object["title"] as? String
        let description = object["description"] as? String
        let ageLimit = intValue(object["age_limit"])

        let playlistCount = intValue(object["playlist_count"]) ?? intValue(object["n_entries"]) ?? (!entries.isEmpty ? entries.count : nil)
        let type = (object["_type"] as? String)?.lowercased()
        let isPlaylist = type == "playlist" || (playlistCount ?? 0) > 1
        let liveStatus = (object["live_status"] as? String)?.lowercased()
        let isLive = boolValue(object["is_live"]) || (liveStatus != nil && liveStatus != "not_live")
        let hasFormats = !formats.isEmpty
        let hasSeparateAV = formatsContainSeparateAV(formats)

        let metadataFields = [
            object["title"],
            object["uploader"],
            object["channel"],
            object["description"],
            object["upload_date"]
        ]
        let hasMetadataFields = metadataFields.contains(where: { value in
            guard let value else { return false }
            if let text = value as? String { return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            return true
        })

        let domain =
            (object["webpage_url_domain"] as? String) ??
            hostFromURLString(object["webpage_url"] as? String) ??
            hostFromURLString(fallbackURL)

        let availability = (object["availability"] as? String)?.lowercased() ?? ""
        let authLikelyRequired = availability.contains("private") || availability.contains("subscriber") || availability.contains("premium")

        return SiteCapabilitySnapshot(
            siteName: object["extractor"] as? String,
            extractorKey: object["extractor_key"] as? String,
            domain: domain,
            isPlaylistDetected: isPlaylist,
            playlistCount: playlistCount,
            isLive: isLive,
            hasFormats: hasFormats,
            hasSeparateAV: hasSeparateAV,
            hasSubtitles: !subtitles.isEmpty,
            hasAutoCaptions: !autoCaptions.isEmpty,
            hasChapters: !chapters.isEmpty,
            hasThumbnails: !thumbnails.isEmpty,
            hasMetadataFields: hasMetadataFields,
            authLikelyRequired: authLikelyRequired,
            confidence: .high,
            title: title,
            descriptionText: description,
            tags: tags,
            ageLimit: ageLimit
        )
    }

    private func heuristicSnapshot(for url: String) -> SiteCapabilitySnapshot {
        let components = URLComponents(string: url)
        let queryItems = components?.queryItems ?? []
        let hasListQuery = queryItems.contains(where: { $0.name.lowercased() == "list" && !($0.value ?? "").isEmpty })
        let path = components?.path.lowercased() ?? ""
        let host = components?.host?.lowercased()
        let looksLive = path.contains("/live") || queryItems.contains(where: { $0.name.lowercased().contains("live") })

        return SiteCapabilitySnapshot(
            siteName: host,
            extractorKey: nil,
            domain: host,
            isPlaylistDetected: hasListQuery || path.contains("playlist"),
            playlistCount: nil,
            isLive: looksLive,
            hasFormats: false,
            hasSeparateAV: false,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: false,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .unknown,
            title: nil,
            descriptionText: nil,
            tags: [],
            ageLimit: nil
        )
    }

    private func formatsContainSeparateAV(_ formats: [[String: Any]]) -> Bool {
        var hasVideoOnly = false
        var hasAudioOnly = false
        for format in formats {
            let vcodec = ((format["vcodec"] as? String) ?? "").lowercased()
            let acodec = ((format["acodec"] as? String) ?? "").lowercased()
            if !vcodec.isEmpty && vcodec != "none" && (acodec.isEmpty || acodec == "none") {
                hasVideoOnly = true
            }
            if !acodec.isEmpty && acodec != "none" && (vcodec.isEmpty || vcodec == "none") {
                hasAudioOnly = true
            }
            if hasVideoOnly && hasAudioOnly {
                return true
            }
        }
        return false
    }

    private func intValue(_ value: Any?) -> Int? {
        if let int = value as? Int { return int }
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private func boolValue(_ value: Any?) -> Bool {
        if let bool = value as? Bool { return bool }
        if let number = value as? NSNumber { return number.boolValue }
        if let text = value as? String {
            return ["1", "true", "yes", "y"].contains(text.lowercased())
        }
        return false
    }

    private func hostFromURLString(_ raw: String?) -> String? {
        guard let raw, let components = URLComponents(string: raw) else { return nil }
        return components.host?.lowercased()
    }

    private func parseLastJSONObject(from text: String) -> [String: Any]? {
        let lines = text.split(whereSeparator: \.isNewline)
        for line in lines.reversed() {
            let trimmed = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let data = trimmed.data(using: .utf8) else { continue }
            guard let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let object = json as? [String: Any] {
                return object
            }
        }
        return nil
    }
}
