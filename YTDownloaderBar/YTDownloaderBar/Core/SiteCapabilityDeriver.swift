import Foundation

protocol SiteCapabilityDeriving {
    func derive(from object: [String: Any], fallbackURL: String) -> SiteCapabilitySnapshot
}

struct SiteCapabilityDeriver: SiteCapabilityDeriving {
    func derive(from object: [String: Any], fallbackURL: String) -> SiteCapabilitySnapshot {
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
            if let text = value as? String {
                return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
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
}
