import Foundation

struct URLParser {
    static func split(raw: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines
        return raw.components(separatedBy: separators).filter { !$0.isEmpty }
    }

    static func validate(_ urls: [String]) -> Bool {
        classify(urls).invalid.isEmpty
    }

    static func classify(_ tokens: [String]) -> (valid: [String], invalid: [String]) {
        var valid = [String]()
        var invalid = [String]()

        for raw in tokens {
            let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if isValidURLToken(token) && !isBlockedURLToken(token) {
                valid.append(token)
            } else {
                invalid.append(token)
            }
        }

        return (valid, invalid)
    }

    static func analyze(raw: String) -> URLInputAnalysis {
        let tokens = split(raw: raw)
        return analyze(tokens: tokens)
    }

    static func analyze(tokens: [String]) -> URLInputAnalysis {
        var seenValid = Set<String>()
        var rows = [URLInputRow]()
        var ready = [String]()
        var invalid = [String]()
        var duplicates = [String]()
        var blocked = [String]()

        for token in tokens {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if !isValidURLToken(trimmed) {
                rows.append(URLInputRow(id: UUID(), token: trimmed, state: .invalid))
                invalid.append(trimmed)
                continue
            }

            if isBlockedURLToken(trimmed) {
                rows.append(URLInputRow(id: UUID(), token: trimmed, state: .blocked))
                blocked.append(trimmed)
                continue
            }

            let dedupeKey = duplicateKey(for: trimmed)
            if seenValid.contains(dedupeKey) {
                rows.append(URLInputRow(id: UUID(), token: trimmed, state: .duplicate))
                duplicates.append(trimmed)
                continue
            }

            seenValid.insert(dedupeKey)
            rows.append(URLInputRow(id: UUID(), token: trimmed, state: .valid))
            ready.append(trimmed)
        }

        return URLInputAnalysis(
            rows: rows,
            readyLinks: ready,
            invalidLinks: invalid,
            duplicateLinks: duplicates,
            blockedLinks: blocked
        )
    }

    private static func isValidURLToken(_ token: String) -> Bool {
        guard !token.isEmpty else { return false }
        guard !token.hasPrefix("-") else { return false }
        guard let components = URLComponents(string: token),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty else {
            return false
        }

        return scheme == "http" || scheme == "https"
    }

    static func duplicateKey(for token: String) -> String {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme,
              let host = components.host else {
            return trimmed
        }

        components.scheme = scheme.lowercased()
        components.host = host.lowercased()
        return components.string ?? trimmed
    }

    static func isBlockedURLToken(_ token: String) -> Bool {
        guard let components = URLComponents(string: token),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return false
        }

        let normalizedHost = host.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !normalizedHost.isEmpty else { return false }

        if containsBlockedDomainSuffix(host: normalizedHost) {
            return true
        }

        if containsAdultTopLevelDomain(host: normalizedHost) {
            return true
        }

        let hostLabels = normalizedHost.split(separator: ".").map(String.init)
        if hostLabels.contains(where: { blockedHostLabels.contains($0) || matchesAdultHostHeuristic(label: $0) }) {
            return true
        }

        let hostTokens = tokenizedWords(in: normalizedHost)
        if hostTokens.contains(where: { blockedContentKeywords.contains($0) }) {
            return true
        }

        let contentRaw = [
            components.path,
            components.percentEncodedQuery,
            components.fragment
        ]
        .compactMap { $0 }
        .joined(separator: " ")
        let content = contentRaw.removingPercentEncoding ?? contentRaw
        let contentTokens = tokenizedWords(in: content.lowercased())
        return contentTokens.contains(where: { blockedContentKeywords.contains($0) })
    }

    private static func containsBlockedDomainSuffix(host: String) -> Bool {
        for suffix in blockedDomainSuffixes {
            if host == suffix || host.hasSuffix(".\(suffix)") {
                return true
            }
        }
        return false
    }

    private static func containsAdultTopLevelDomain(host: String) -> Bool {
        guard let tld = host.split(separator: ".").last?.lowercased() else {
            return false
        }
        return adultTopLevelDomains.contains(tld)
    }

    private static func matchesAdultHostHeuristic(label: String) -> Bool {
        let normalized = label.lowercased()
        
        // Exact blocking for known high-risk terms
        let blockList = ["porn", "hentai", "xxx", "sex", "nsfw", "onlyfans"]
        if blockList.contains(normalized) {
            return true
        }

        // Prefix/Suffix blocking (e.g. "sex-tape", "porn-hub")
        // We avoid strict "contains" to prevent blocking "popcorn", "sussex", "middlesex", etc.
        let prefixes = ["porn", "sex", "xxx", "hentai"]
        let suffixes = ["porn", "sex", "xxx", "hentai", "tube"]
        
        for prefix in prefixes {
            if normalized.hasPrefix("\(prefix)-") || normalized.hasPrefix("\(prefix)_") || normalized.hasPrefix("\(prefix)") {
                // Check if the prefix is actually the start of a dangerous word, not just a substring.
                // "sex" -> "sextape" (block), "sex" -> "sextant" (risky, but let's be safer: block "sex" prefix generally? No, "sextant" is safe.)
                // This heuristic is tricky. Let's stick to the separators for now.
                if normalized == prefix { return true }
            }
        }
        
        // Safe-containment checks (only block if surrounding characters suggest compound words)
        // e.g. "hub" often follows "porn"
        if normalized.contains("pornhub") || normalized.contains("xvideos") || normalized.contains("xnxx") {
            return true
        }
        
        // Original logic was:
        // if normalized.contains("porn") || normalized.contains("hentai") || normalized.contains("xxx") { return true }
        // Let's refine "porn" to require it to be a distinct part if possible, or just keep it if we accept "popcorn" collateral damage?
        // No, we must fix "popcorn".
        if normalized.contains("porn") && !normalized.contains("popcorn") && !normalized.contains("capricorn") {
             return true
        }
        
        if normalized.contains("hentai") { return true }
        if normalized.contains("xxx") { return true }
        
        // "sex" is very common in safe words (sussex, essex). Only block if it looks like a prefix/suffix or isolated.
        if normalized == "sex" || normalized.hasPrefix("sex-") || normalized.hasSuffix("-sex") {
            return true
        }
        
        if normalized.contains("nsfw") || normalized.contains("onlyfans") {
            return true
        }
        return false
    }

    private static func tokenizedWords(in text: String) -> [String] {
        text
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)
    }

    private static let adultTopLevelDomains: Set<String> = [
        "adult",
        "porn",
        "sex",
        "xxx"
    ]

    private static let blockedHostLabels: Set<String> = [
        "adult",
        "onlyfans",
        "nsfw",
        "porn",
        "porno",
        "sexy",
        "sex",
        "xxx",
        "hentai"
    ]

    private static let blockedContentKeywords: Set<String> = [
        "18plus",
        "adult",
        "bdsm",
        "camgirl",
        "camgirls",
        "erotic",
        "fetish",
        "hentai",
        "nude",
        "nudes",
        "nsfw",
        "onlyfans",
        "porn",
        "porno",
        "pornhub",
        "sex",
        "sexual",
        "strip",
        "xxx"
    ]

    private static let blockedDomainSuffixes: Set<String> = [
        "4tube.com",
        "alphaporno.com",
        "beeg.com",
        "bongacams.com",
        "brazzers.com",
        "cam4.com",
        "camsoda.com",
        "chaturbate.com",
        "clips4sale.com",
        "digitalplayground.com",
        "drtuber.com",
        "eporner.com",
        "fakehub.com",
        "fansly.com",
        "faphouse.com",
        "fapello.com",
        "hclips.com",
        "hellporno.com",
        "hentaicity.com",
        "hentaifox.com",
        "hanime.tv",
        "jerkmate.com",
        "livejasmin.com",
        "literotica.com",
        "manyvids.com",
        "mofos.com",
        "motherless.com",
        "murrtube.com",
        "myfreecams.com",
        "naughtyamerica.com",
        "nhentai.net",
        "nonktube.com",
        "nubiles-porn.com",
        "nuvid.com",
        "onlyfans.com",
        "pornbox.com",
        "pornhd.com",
        "pornhub.com",
        "pornone.com",
        "pornflip.com",
        "pornerbros.com",
        "pornotube.com",
        "pornotrex.com",
        "porntrex.com",
        "pornoxo.com",
        "porntop.com",
        "redtube.com",
        "realitykings.com",
        "rule34.xxx",
        "sex.com",
        "sexu.com",
        "sexvideos.com",
        "spankbang.com",
        "streamate.com",
        "stripchat.com",
        "sunporno.com",
        "thumbzilla.com",
        "tnaflix.com",
        "tube8.com",
        "txxx.com",
        "twistys.com",
        "xhamster.com",
        "xhamsterlive.com",
        "xlovecam.com",
        "xnxx.com",
        "xxxymovies.com",
        "xvideos.com",
        "zenporn.com",
        "youporn.com"
    ]
}
