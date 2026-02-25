import Foundation
import CryptoKit
import Security

protocol PINStore {
    func loadPINHash() -> String?
    func savePINHash(_ hash: String) throws
    func clearPINHash() throws
}

enum PINStoreError: Error {
    case unexpectedStatus(OSStatus)
}

final class KeychainPINStore: PINStore {
    struct Configuration {
        let service: String
        let account: String
        let accessible: CFString
        let accessGroup: String?

        static let `default` = Configuration(
            service: (Bundle.main.bundleIdentifier ?? "com.fadelwaheed.ytdownloader") + ".safety.pin",
            account: "pin.hash",
            accessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
            accessGroup: nil
        )
    }

    private let configuration: Configuration

    init(configuration: Configuration = .default) {
        self.configuration = configuration
    }

    func loadPINHash() -> String? {
        var query = baseQuery()
        query[kSecReturnData as String] = kCFBooleanTrue
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        switch status {
        case errSecSuccess:
            guard let data = item as? Data, let value = String(data: data, encoding: .utf8), !value.isEmpty else {
                return nil
            }
            return value
        case errSecItemNotFound:
            return nil
        default:
            return nil
        }
    }

    func savePINHash(_ hash: String) throws {
        let data = Data(hash.utf8)
        var attributes = baseQuery()
        attributes[kSecValueData as String] = data
        attributes[kSecAttrAccessible as String] = configuration.accessible

        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return
        }
        if addStatus == errSecDuplicateItem {
            let updateStatus = SecItemUpdate(
                baseQuery() as CFDictionary,
                [kSecValueData as String: data] as CFDictionary
            )
            guard updateStatus == errSecSuccess else {
                throw PINStoreError.unexpectedStatus(updateStatus)
            }
            return
        }
        throw PINStoreError.unexpectedStatus(addStatus)
    }

    func clearPINHash() throws {
        let status = SecItemDelete(baseQuery() as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw PINStoreError.unexpectedStatus(status)
        }
    }

    private func baseQuery() -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: configuration.service,
            kSecAttrAccount as String: configuration.account
        ]
        if let accessGroup = configuration.accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }
}

enum PINVerificationResult: Equatable {
    case success
    case invalid(remainingAttempts: Int)
    case locked(remainingSeconds: TimeInterval)
    case notConfigured
}

struct SafetyPreviewResult: Equatable {
    var analysis: URLInputAnalysis
    var reasonsByURL: [String: String]
}

protocol SafetyManaging {
    func enforcedMode(_ configured: SafetyMode) -> SafetyMode
    func evaluate(
        url: String,
        snapshot: SiteCapabilitySnapshot?,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings
    ) -> SafetyEvaluationOutcome
    func preview(
        analysis: URLInputAnalysis,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings,
        snapshotProvider: (String) -> SiteCapabilitySnapshot?
    ) -> SafetyPreviewResult
    func recordAudit(
        mode: SafetyMode,
        decision: PolicyDecision,
        reasonCode: SafetyReasonCode,
        domain: String?,
        extractorKey: String?,
        overrideUsed: Bool,
        note: String?
    ) -> [SafetyAuditEvent]
}

final class SafetyManager: SafetyManaging {
    private let policyEngine: SafetyPolicyEngine
    private let auditStore: SafetyAuditStore?
    private let nowProvider: () -> Date

    init(
        policyEngine: SafetyPolicyEngine,
        auditStore: SafetyAuditStore?,
        nowProvider: @escaping () -> Date
    ) {
        self.policyEngine = policyEngine
        self.auditStore = auditStore
        self.nowProvider = nowProvider
    }

    func enforcedMode(_ configured: SafetyMode) -> SafetyMode {
        configured == .off ? .balanced : configured
    }

    func evaluate(
        url: String,
        snapshot: SiteCapabilitySnapshot?,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings
    ) -> SafetyEvaluationOutcome {
        let extractorKey = snapshot?.extractorKey
        let context = SafetyEvaluationContext(
            url: url,
            resolvedDomain: snapshot?.domain,
            extractorKey: extractorKey,
            title: snapshot?.title,
            description: snapshot?.descriptionText,
            tags: snapshot?.tags ?? [],
            ageLimit: snapshot?.ageLimit,
            usedGenericExtractor: extractorKey?.lowercased() == "generic"
        )
        return policyEngine.evaluate(
            mode: enforcedMode(configuredMode),
            policy: policy,
            context: context
        )
    }

    func preview(
        analysis: URLInputAnalysis,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings,
        snapshotProvider: (String) -> SiteCapabilitySnapshot?
    ) -> SafetyPreviewResult {
        var reasonsByURL: [String: String] = [:]
        var blockedSet = Set(analysis.blockedLinks)

        for blocked in analysis.blockedLinks {
            let outcome = evaluate(
                url: blocked,
                snapshot: snapshotProvider(blocked),
                configuredMode: configuredMode,
                policy: policy
            )
            reasonsByURL[blocked] = outcome.message
        }

        for link in analysis.readyLinks {
            let outcome = evaluate(
                url: link,
                snapshot: snapshotProvider(link),
                configuredMode: configuredMode,
                policy: policy
            )
            if outcome.decision == .block {
                blockedSet.insert(link)
                reasonsByURL[link] = outcome.message
            }
        }

        guard !blockedSet.isEmpty else {
            return SafetyPreviewResult(analysis: analysis, reasonsByURL: reasonsByURL)
        }

        let updatedRows = analysis.rows.map { row -> URLInputRow in
            if row.state == .valid && blockedSet.contains(row.token) {
                return URLInputRow(id: row.id, token: row.token, state: .blocked)
            }
            return row
        }

        let ready = analysis.readyLinks.filter { !blockedSet.contains($0) }
        var blocked = updatedRows
            .filter { $0.state == .blocked }
            .map(\.token)
        for token in analysis.blockedLinks where !blocked.contains(token) {
            blocked.append(token)
        }

        return SafetyPreviewResult(
            analysis: URLInputAnalysis(
                rows: updatedRows,
                readyLinks: ready,
                invalidLinks: analysis.invalidLinks,
                duplicateLinks: analysis.duplicateLinks,
                blockedLinks: blocked
            ),
            reasonsByURL: reasonsByURL
        )
    }

    func recordAudit(
        mode: SafetyMode,
        decision: PolicyDecision,
        reasonCode: SafetyReasonCode,
        domain: String?,
        extractorKey: String?,
        overrideUsed: Bool,
        note: String?
    ) -> [SafetyAuditEvent] {
        guard let auditStore else { return [] }
        auditStore.append(
            SafetyAuditEvent(
                timestamp: nowProvider(),
                mode: mode,
                decision: decision,
                reasonCode: reasonCode,
                domain: domain,
                extractorKey: extractorKey,
                overrideUsed: overrideUsed,
                note: note
            )
        )
        return auditStore.recent(limit: 100).reversed()
    }
}

final class PINService {
    private let defaults: UserDefaults
    private let store: PINStore
    private let maxAttempts: Int
    private let lockoutDuration: TimeInterval
    private let overrideTTL: TimeInterval

    private let hashKey = "SafetyPIN.Hash"
    private let attemptsKey = "SafetyPIN.Attempts"
    private let lockoutUntilKey = "SafetyPIN.LockoutUntil"
    private let overrideUntilKey = "SafetyPIN.OverrideUntil"

    init(
        defaults: UserDefaults = .standard,
        store: PINStore? = nil,
        maxAttempts: Int = 5,
        lockoutDuration: TimeInterval = 15 * 60,
        overrideTTL: TimeInterval = 10 * 60
    ) {
        self.defaults = defaults
        self.store = store ?? KeychainPINStore()
        self.maxAttempts = max(1, maxAttempts)
        self.lockoutDuration = max(1, lockoutDuration)
        self.overrideTTL = max(1, overrideTTL)
        migrateLegacyHashIfNeeded()
    }

    var isConfigured: Bool {
        guard let hash = storedHash() else { return false }
        return !hash.isEmpty
    }

    func setPIN(_ rawPIN: String) -> Bool {
        guard let normalized = normalizedPIN(rawPIN) else { return false }
        do {
            try store.savePINHash(hash(of: normalized))
            defaults.removeObject(forKey: hashKey)
        } catch {
            return false
        }
        resetAttempts()
        clearOverride()
        return true
    }

    func clearPIN() {
        try? store.clearPINHash()
        defaults.removeObject(forKey: hashKey)
        resetAttempts()
        clearOverride()
    }

    func verify(pin rawPIN: String, now: Date = Date()) -> PINVerificationResult {
        guard isConfigured else { return .notConfigured }

        if let remaining = remainingLockout(now: now), remaining > 0 {
            return .locked(remainingSeconds: remaining)
        }

        guard let normalized = normalizedPIN(rawPIN) else {
            return consumeFailedAttempt(now: now)
        }

        let incomingHash = hash(of: normalized)
        let storedHash = storedHash() ?? ""

        if incomingHash == storedHash {
            resetAttempts()
            beginOverride(now: now)
            return .success
        }

        return consumeFailedAttempt(now: now)
    }

    func beginOverride(now: Date = Date()) {
        defaults.set(now.addingTimeInterval(overrideTTL).timeIntervalSince1970, forKey: overrideUntilKey)
    }

    func clearOverride() {
        defaults.removeObject(forKey: overrideUntilKey)
    }

    func isOverrideActive(now: Date = Date()) -> Bool {
        guard let until = overrideUntil(now: now) else { return false }
        return until.timeIntervalSince(now) > 0
    }

    func remainingLockout(now: Date = Date()) -> TimeInterval? {
        let lockoutValue = defaults.double(forKey: lockoutUntilKey)
        guard lockoutValue > 0 else { return nil }
        let lockoutUntil = Date(timeIntervalSince1970: lockoutValue)
        let remaining = lockoutUntil.timeIntervalSince(now)
        if remaining <= 0 {
            defaults.removeObject(forKey: lockoutUntilKey)
            resetAttempts()
            return nil
        }
        return remaining
    }

    func overrideRemaining(now: Date = Date()) -> TimeInterval? {
        guard let until = overrideUntil(now: now) else { return nil }
        let remaining = until.timeIntervalSince(now)
        return remaining > 0 ? remaining : nil
    }

    private func consumeFailedAttempt(now: Date) -> PINVerificationResult {
        let attempts = defaults.integer(forKey: attemptsKey) + 1
        defaults.set(attempts, forKey: attemptsKey)

        if attempts >= maxAttempts {
            let lockoutUntil = now.addingTimeInterval(lockoutDuration)
            defaults.set(lockoutUntil.timeIntervalSince1970, forKey: lockoutUntilKey)
            return .locked(remainingSeconds: lockoutDuration)
        }

        return .invalid(remainingAttempts: max(0, maxAttempts - attempts))
    }

    private func overrideUntil(now: Date) -> Date? {
        let value = defaults.double(forKey: overrideUntilKey)
        guard value > 0 else { return nil }
        let until = Date(timeIntervalSince1970: value)
        if until.timeIntervalSince(now) <= 0 {
            defaults.removeObject(forKey: overrideUntilKey)
            return nil
        }
        return until
    }

    private func normalizedPIN(_ rawPIN: String) -> String? {
        let filtered = rawPIN
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .filter { $0.isNumber }
        guard filtered.count >= 4 else { return nil }
        return filtered
    }

    private func storedHash() -> String? {
        if let stored = store.loadPINHash(), !stored.isEmpty {
            return stored
        }
        if let legacy = defaults.string(forKey: hashKey), !legacy.isEmpty {
            return legacy
        }
        return nil
    }

    private func migrateLegacyHashIfNeeded() {
        guard let legacy = defaults.string(forKey: hashKey), !legacy.isEmpty else { return }
        if let existing = store.loadPINHash(), !existing.isEmpty {
            defaults.removeObject(forKey: hashKey)
            return
        }
        do {
            try store.savePINHash(legacy)
            defaults.removeObject(forKey: hashKey)
        } catch {
            // Keep legacy value so verification still works if keychain is unavailable.
        }
    }

    private func hash(of value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func resetAttempts() {
        defaults.set(0, forKey: attemptsKey)
        defaults.removeObject(forKey: lockoutUntilKey)
    }
}
