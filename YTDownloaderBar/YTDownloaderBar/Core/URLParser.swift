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
        // Hardened Validation
        guard !token.isEmpty else { return false }
        
        // 1. Reject flag-like inputs
        if token.hasPrefix("-") { return false }
        
        // 2. Reject shell metacharacters (Blocklist)
        if containsDisallowedShellSyntax(token) { return false }
        
        // 3. Strict Character Allowlist (Regex)
        // Allow: alphanumeric, - . _ ~ : / ? # [ ] @ ! $ & ' ( ) * + , ; = %
        // This covers standard RFC 3986 characters.
        // We use a negated set to find invalid characters.
        let allowedPattern = "^[a-zA-Z0-9\\-._~:/?#\\[\\]@!$&'()*+,;=%]+$"
        guard token.range(of: allowedPattern, options: .regularExpression) != nil else {
            return false
        }
        
        // 4. Scheme & Host Validation via URLComponents
        guard let components = URLComponents(string: token),
              let scheme = components.scheme?.lowercased(),
              let host = components.host,
              !host.isEmpty else {
            return false
        }

        return scheme == "http" || scheme == "https"
    }

    private static func containsDisallowedShellSyntax(_ token: String) -> Bool {
        // Check for control characters
        if token.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
            return true
        }

        // Explicit blocklist for dangerous shell markers
        let blockedMarkers = [
            ";", "`", "|", "<", ">", "\\", "$(", "${", "&&", "||", "\n", "\r", "\t"
        ]
        return blockedMarkers.contains { token.contains($0) }
    }

    static func canonicalURLKey(for token: String) -> String {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard var components = URLComponents(string: trimmed),
              let scheme = components.scheme,
              let host = components.host else {
            return trimmed
        }

        components.scheme = scheme.lowercased()
        components.host = host.lowercased()
        components.fragment = nil

        if let queryItems = components.queryItems {
            let filtered = queryItems
                .filter { item in
                    let name = item.name.lowercased()
                    if name.hasPrefix("utm_") { return false }
                    return !trackingQueryItemNames.contains(name)
                }
                .sorted { lhs, rhs in
                    if lhs.name == rhs.name {
                        return (lhs.value ?? "") < (rhs.value ?? "")
                    }
                    return lhs.name < rhs.name
                }
            components.queryItems = filtered.isEmpty ? nil : filtered
        }
        return components.string ?? trimmed
    }

    static func duplicateKey(for token: String) -> String {
        canonicalURLKey(for: token)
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
        // Removing percent encoding might reveal keywords hidden in encoding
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
        
        let blockList = ["porn", "hentai", "xxx", "sex", "nsfw", "onlyfans"]
        if blockList.contains(normalized) {
            return true
        }

        let prefixes = ["porn", "sex", "xxx", "hentai"]
        
        for prefix in prefixes {
            if normalized.hasPrefix("\(prefix)-") || normalized.hasPrefix("\(prefix)_") {
                return true
            }
            if normalized == prefix { return true }
        }
        
        if normalized.contains("pornhub") || normalized.contains("xvideos") || normalized.contains("xnxx") {
            return true
        }
        
        if normalized.contains("porn") && !normalized.contains("popcorn") && !normalized.contains("capricorn") {
             return true
        }
        
        if normalized.contains("hentai") { return true }
        if normalized.contains("xxx") { return true }
        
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
        "adult", "porn", "sex", "xxx"
    ]

    private static let blockedHostLabels: Set<String> = [
        "adult", "onlyfans", "nsfw", "porn", "porno", "sexy", "sex", "xxx", "hentai"
    ]

    private static let blockedContentKeywords: Set<String> = [
        "18plus", "adult", "bdsm", "camgirl", "camgirls", "erotic", "fetish", "hentai", 
        "nude", "nudes", "nsfw", "onlyfans", "porn", "porno", "pornhub", "sex", "sexual", 
        "strip", "xxx"
    ]

    private static let blockedDomainSuffixes: Set<String> = [
        "4tube.com", "alphaporno.com", "beeg.com", "bongacams.com", "brazzers.com",
        "cam4.com", "camsoda.com", "chaturbate.com", "clips4sale.com", "digitalplayground.com",
        "drtuber.com", "eporner.com", "fakehub.com", "fansly.com", "faphouse.com", "fapello.com",
        "hclips.com", "hellporno.com", "hentaicity.com", "hentaifox.com", "hanime.tv",
        "jerkmate.com", "livejasmin.com", "literotica.com", "manyvids.com", "mofos.com",
        "motherless.com", "murrtube.com", "myfreecams.com", "naughtyamerica.com", "nhentai.net",
        "nonktube.com", "nubiles-porn.com", "nuvid.com", "onlyfans.com", "pornbox.com",
        "pornhd.com", "pornhub.com", "pornone.com", "pornflip.com", "pornerbros.com",
        "pornotube.com", "pornotrex.com", "porntrex.com", "pornoxo.com", "porntop.com",
        "redtube.com", "realitykings.com", "rule34.xxx", "sex.com", "sexu.com",
        "sexvideos.com", "spankbang.com", "streamate.com", "stripchat.com", "sunporno.com",
        "thumbzilla.com", "tnaflix.com", "tube8.com", "txxx.com", "twistys.com",
        "xhamster.com", "xhamsterlive.com", "xlovecam.com", "xnxx.com", "xxxymovies.com",
        "xvideos.com", "zenporn.com", "youporn.com"
    ]

    private static let trackingQueryItemNames: Set<String> = [
        "si", "feature", "fbclid", "gclid"
    ]
}
