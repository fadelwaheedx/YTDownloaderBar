import Foundation
import CryptoKit

enum PINVerificationResult: Equatable {
    case success
    case invalid(remainingAttempts: Int)
    case locked(remainingSeconds: TimeInterval)
    case notConfigured
}

final class PINService {
    private let defaults: UserDefaults
    private let maxAttempts: Int
    private let lockoutDuration: TimeInterval
    private let overrideTTL: TimeInterval

    private let hashKey = "SafetyPIN.Hash"
    private let attemptsKey = "SafetyPIN.Attempts"
    private let lockoutUntilKey = "SafetyPIN.LockoutUntil"
    private let overrideUntilKey = "SafetyPIN.OverrideUntil"

    init(
        defaults: UserDefaults = .standard,
        maxAttempts: Int = 5,
        lockoutDuration: TimeInterval = 15 * 60,
        overrideTTL: TimeInterval = 10 * 60
    ) {
        self.defaults = defaults
        self.maxAttempts = max(1, maxAttempts)
        self.lockoutDuration = max(1, lockoutDuration)
        self.overrideTTL = max(1, overrideTTL)
    }

    var isConfigured: Bool {
        guard let hash = defaults.string(forKey: hashKey) else { return false }
        return !hash.isEmpty
    }

    func setPIN(_ rawPIN: String) -> Bool {
        guard let normalized = normalizedPIN(rawPIN) else { return false }
        defaults.set(hash(of: normalized), forKey: hashKey)
        resetAttempts()
        clearOverride()
        return true
    }

    func clearPIN() {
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
        let storedHash = defaults.string(forKey: hashKey) ?? ""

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

    private func hash(of value: String) -> String {
        let digest = SHA256.hash(data: Data(value.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private func resetAttempts() {
        defaults.set(0, forKey: attemptsKey)
        defaults.removeObject(forKey: lockoutUntilKey)
    }
}
