import Foundation

enum SafetyReasonCode: String, Codable, CaseIterable {
    case none
    case strictAllowlistNotConfigured
    case strictAllowlistMiss
    case explicitDenylistDomain
    case explicitDenylistExtractor
    case explicitKeywordMatch
    case strictGenericExtractorBlocked
    case adultDomainHeuristic
    case ageRestricted
}

struct SafetyEvaluationContext: Equatable {
    var url: String
    var resolvedDomain: String?
    var extractorKey: String?
    var title: String?
    var description: String?
    var tags: [String]
    var ageLimit: Int?
    var usedGenericExtractor: Bool

    init(
        url: String,
        resolvedDomain: String? = nil,
        extractorKey: String? = nil,
        title: String? = nil,
        description: String? = nil,
        tags: [String] = [],
        ageLimit: Int? = nil,
        usedGenericExtractor: Bool = false
    ) {
        self.url = url
        self.resolvedDomain = resolvedDomain
        self.extractorKey = extractorKey
        self.title = title
        self.description = description
        self.tags = tags
        self.ageLimit = ageLimit
        self.usedGenericExtractor = usedGenericExtractor
    }
}

struct SafetyEvaluationOutcome: Equatable {
    var decision: PolicyDecision
    var reasonCode: SafetyReasonCode
    var message: String
    var matchedValue: String?

    static let allow = SafetyEvaluationOutcome(
        decision: .allow,
        reasonCode: .none,
        message: "Allowed by current safety policy.",
        matchedValue: nil
    )
}

final class SafetyPolicyEngine {
    private static let defaultAdultKeywords: Set<String> = [
        "18plus",
        "adult",
        "bdsm",
        "erotic",
        "fetish",
        "hentai",
        "nsfw",
        "nude",
        "porn",
        "porno",
        "pornhub",
        "sex",
        "sexual",
        "strip",
        "xxx"
    ]

    func evaluate(mode: SafetyMode, policy: SafetyPolicySettings, context: SafetyEvaluationContext) -> SafetyEvaluationOutcome {
        guard mode != .off else {
            return .allow
        }

        let parsedHost = normalizedDomain(fromURLString: context.url)
        let resolvedHost = normalizedDomain(fromHost: context.resolvedDomain)
        let effectiveHost = resolvedHost ?? parsedHost

        if let age = context.ageLimit, age >= 18 {
            return SafetyEvaluationOutcome(
                decision: .block,
                reasonCode: .ageRestricted,
                message: "Blocked by safety policy: age-restricted content.",
                matchedValue: "age_limit=\(age)"
            )
        }

        let extractorKey = normalizeExtractorKey(context.extractorKey)
        if let extractorKey,
           let matchedExtractor = normalizedValues(policy.denyExtractorKeys).first(where: { $0 == extractorKey }) {
            return SafetyEvaluationOutcome(
                decision: .block,
                reasonCode: .explicitDenylistExtractor,
                message: "Blocked by safety policy: extractor is blocked.",
                matchedValue: matchedExtractor
            )
        }

        if let explicitDomainHit = firstMatchedDomain(candidate: effectiveHost, patterns: normalizedValues(policy.denylistDomains)) {
            return SafetyEvaluationOutcome(
                decision: .block,
                reasonCode: .explicitDenylistDomain,
                message: "Blocked by safety policy: domain is denied.",
                matchedValue: explicitDomainHit
            )
        }

        if URLParser.isBlockedURLToken(context.url) {
            return SafetyEvaluationOutcome(
                decision: .block,
                reasonCode: .adultDomainHeuristic,
                message: "Blocked by adult-domain/content heuristic.",
                matchedValue: effectiveHost
            )
        }

        let mergedKeywords = Self.defaultAdultKeywords.union(normalizedValues(policy.keywordFilters))
        if let keywordHit = firstKeywordHit(context: context, keywords: mergedKeywords) {
            return SafetyEvaluationOutcome(
                decision: .block,
                reasonCode: .explicitKeywordMatch,
                message: "Blocked by safety policy: keyword rule matched.",
                matchedValue: keywordHit
            )
        }

        if mode == .strictAllowlistOnly {
            let allowlist = normalizedValues(policy.allowlistDomains)
            guard !allowlist.isEmpty else {
                return SafetyEvaluationOutcome(
                    decision: .block,
                    reasonCode: .strictAllowlistNotConfigured,
                    message: "Strict mode requires at least one allowlisted domain.",
                    matchedValue: nil
                )
            }

            guard firstMatchedDomain(candidate: effectiveHost, patterns: allowlist) != nil else {
                return SafetyEvaluationOutcome(
                    decision: .block,
                    reasonCode: .strictAllowlistMiss,
                    message: "Blocked by strict allowlist policy.",
                    matchedValue: effectiveHost
                )
            }

            if policy.blockGenericExtractorUnlessAllowlisted,
               context.usedGenericExtractor {
                return SafetyEvaluationOutcome(
                    decision: .block,
                    reasonCode: .strictGenericExtractorBlocked,
                    message: "Blocked by strict policy: generic extractor is not allowed.",
                    matchedValue: extractorKey ?? "generic"
                )
            }
        }

        return .allow
    }

    func normalizedDomain(fromURLString raw: String?) -> String? {
        guard let raw,
              let components = URLComponents(string: raw),
              let host = components.host
        else {
            return nil
        }
        return normalizedDomain(fromHost: host)
    }

    func normalizedDomain(fromHost host: String?) -> String? {
        guard let host else { return nil }
        let normalized = host
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
        return normalized.isEmpty ? nil : normalized
    }

    private func firstMatchedDomain(candidate: String?, patterns: Set<String>) -> String? {
        guard let candidate else { return nil }
        for pattern in patterns {
            if candidate == pattern || candidate.hasSuffix(".\(pattern)") {
                return pattern
            }
        }
        return nil
    }

    private func normalizeExtractorKey(_ extractorKey: String?) -> String? {
        guard let extractorKey else { return nil }
        let normalized = extractorKey
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        return normalized.isEmpty ? nil : normalized
    }

    private func normalizedValues(_ values: [String]) -> Set<String> {
        Set(values.compactMap { value in
            let normalized = value
                .trimmingCharacters(in: CharacterSet(charactersIn: ". \t\n\r"))
                .lowercased()
            return normalized.isEmpty ? nil : normalized
        })
    }

    private func firstKeywordHit(context: SafetyEvaluationContext, keywords: Set<String>) -> String? {
        guard !keywords.isEmpty else { return nil }
        let fields = [
            context.url,
            context.title ?? "",
            context.description ?? "",
            context.tags.joined(separator: " ")
        ]
        .joined(separator: " ")
        .lowercased()

        let tokens = fields
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .map(String.init)

        return tokens.first(where: { keywords.contains($0) })
    }
}
