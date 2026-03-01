import Foundation

struct SafetyPolicyBundle: Codable, Equatable {
    var version: Int
    var exportedAt: Date
    var sourceBundleIdentifier: String
    var safetyMode: SafetyMode
    var policy: SafetyPolicySettings

    static func makeDefault(
        bundleIdentifier: String = Bundle.main.bundleIdentifier ?? "com.fadelwaheed.yt-downloader",
        safetyMode: SafetyMode,
        policy: SafetyPolicySettings,
        now: Date = Date()
    ) -> SafetyPolicyBundle {
        SafetyPolicyBundle(
            version: 1,
            exportedAt: now,
            sourceBundleIdentifier: bundleIdentifier,
            safetyMode: safetyMode,
            policy: policy
        )
    }
}

enum SafetyPolicyBundleServiceError: LocalizedError {
    case unsupportedVersion(Int)
    case invalidData

    var errorDescription: String? {
        switch self {
        case .unsupportedVersion(let version):
            return "Unsupported safety policy bundle version: \(version)."
        case .invalidData:
            return "Safety policy bundle is invalid or corrupted."
        }
    }
}

protocol SafetyPolicyBundling {
    func encode(_ bundle: SafetyPolicyBundle) throws -> Data
    func decode(_ data: Data) throws -> SafetyPolicyBundle
}

struct SafetyPolicyBundleService: SafetyPolicyBundling {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func encode(_ bundle: SafetyPolicyBundle) throws -> Data {
        let normalized = normalize(bundle)
        return try encoder.encode(normalized)
    }

    func decode(_ data: Data) throws -> SafetyPolicyBundle {
        guard !data.isEmpty else {
            throw SafetyPolicyBundleServiceError.invalidData
        }
        let bundle = try decoder.decode(SafetyPolicyBundle.self, from: data)
        guard bundle.version == 1 else {
            throw SafetyPolicyBundleServiceError.unsupportedVersion(bundle.version)
        }
        return normalize(bundle)
    }

    private func normalize(_ bundle: SafetyPolicyBundle) -> SafetyPolicyBundle {
        var normalized = bundle
        normalized.policy.allowlistDomains = normalizeRules(bundle.policy.allowlistDomains)
        normalized.policy.denylistDomains = normalizeRules(bundle.policy.denylistDomains)
        normalized.policy.denyExtractorKeys = normalizeRules(bundle.policy.denyExtractorKeys)
        normalized.policy.keywordFilters = normalizeRules(bundle.policy.keywordFilters)
        return normalized
    }

    private func normalizeRules(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var normalized: [String] = []
        normalized.reserveCapacity(values.count)
        for value in values {
            let token = value
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !token.isEmpty else { continue }
            guard !seen.contains(token) else { continue }
            seen.insert(token)
            normalized.append(token)
        }
        return normalized
    }
}
