import XCTest
@testable import YT_Downloader

final class PINServiceTests: XCTestCase {
    private final class InMemoryPINStore: PINStore {
        var pinHash: String?

        func loadPINHash() -> String? {
            pinHash
        }

        func savePINHash(_ hash: String) throws {
            pinHash = hash
        }

        func clearPINHash() throws {
            pinHash = nil
        }
    }

    private func makeDefaults() -> UserDefaults {
        let suite = "PINServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    private func makeService(
        defaults: UserDefaults? = nil,
        store: InMemoryPINStore = InMemoryPINStore(),
        maxAttempts: Int = 5,
        lockoutDuration: TimeInterval = 15 * 60,
        overrideTTL: TimeInterval = 10 * 60
    ) -> (service: PINService, defaults: UserDefaults, store: InMemoryPINStore) {
        let resolvedDefaults = defaults ?? makeDefaults()
        let service = PINService(
            defaults: resolvedDefaults,
            store: store,
            maxAttempts: maxAttempts,
            lockoutDuration: lockoutDuration,
            overrideTTL: overrideTTL
        )
        return (service, resolvedDefaults, store)
    }

    func testSetPinRequiresAtLeastFourDigits() {
        let service = makeService().service
        XCTAssertFalse(service.setPIN("12"))
        XCTAssertFalse(service.isConfigured)
        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertTrue(service.isConfigured)
    }

    func testVerifySuccessEnablesOverrideTTL() {
        let service = makeService(overrideTTL: 60).service
        XCTAssertTrue(service.setPIN("1234"))

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(service.verify(pin: "1234", now: now), .success)
        XCTAssertTrue(service.isOverrideActive(now: now.addingTimeInterval(30)))
        XCTAssertFalse(service.isOverrideActive(now: now.addingTimeInterval(61)))
    }

    func testVerifyInvalidEventuallyLocksOut() {
        let service = makeService(maxAttempts: 3, lockoutDuration: 120).service
        XCTAssertTrue(service.setPIN("1234"))

        XCTAssertEqual(service.verify(pin: "9999", now: Date(timeIntervalSince1970: 100)), .invalid(remainingAttempts: 2))
        XCTAssertEqual(service.verify(pin: "9999", now: Date(timeIntervalSince1970: 101)), .invalid(remainingAttempts: 1))

        switch service.verify(pin: "9999", now: Date(timeIntervalSince1970: 102)) {
        case .locked(let remaining):
            XCTAssertGreaterThanOrEqual(remaining, 119)
        default:
            XCTFail("Expected lockout")
        }

        switch service.verify(pin: "1234", now: Date(timeIntervalSince1970: 103)) {
        case .locked:
            break
        default:
            XCTFail("Expected lockout while within lock window")
        }
    }

    func testLockoutExpiresAndAllowsValidPIN() {
        let service = makeService(maxAttempts: 2, lockoutDuration: 10).service
        XCTAssertTrue(service.setPIN("1234"))

        _ = service.verify(pin: "9999", now: Date(timeIntervalSince1970: 50))
        _ = service.verify(pin: "9999", now: Date(timeIntervalSince1970: 51))

        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 70)), .success)
    }

    func testVerifyWithoutConfiguredPinReturnsNotConfigured() {
        let service = makeService().service
        XCTAssertEqual(service.verify(pin: "1234"), .notConfigured)
    }

    func testClearPINRemovesConfigurationAndOverrideState() {
        let service = makeService(overrideTTL: 120).service
        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 10)), .success)
        XCTAssertTrue(service.isConfigured)
        XCTAssertTrue(service.isOverrideActive(now: Date(timeIntervalSince1970: 11)))

        service.clearPIN()

        XCTAssertFalse(service.isConfigured)
        XCTAssertFalse(service.isOverrideActive(now: Date(timeIntervalSince1970: 11)))
        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 12)), .notConfigured)
    }

    func testOverrideRemainingReturnsNilWhenExpired() {
        let service = makeService(overrideTTL: 5).service
        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 100)), .success)

        let activeRemaining = service.overrideRemaining(now: Date(timeIntervalSince1970: 102))
        XCTAssertNotNil(activeRemaining)
        XCTAssertGreaterThan(activeRemaining ?? 0, 0)

        XCTAssertNil(service.overrideRemaining(now: Date(timeIntervalSince1970: 106)))
        XCTAssertFalse(service.isOverrideActive(now: Date(timeIntervalSince1970: 106)))
    }

    func testSetPINPersistsInPINStoreInsteadOfUserDefaultsHashKey() {
        let store = InMemoryPINStore()
        let built = makeService(store: store)
        let service = built.service
        let defaults = built.defaults

        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertNotNil(store.loadPINHash())
        XCTAssertNil(defaults.string(forKey: "SafetyPIN.Hash"))
        XCTAssertTrue(service.isConfigured)
    }

    func testMigrationReadsLegacyDefaultsHashIntoPINStoreOnInit() {
        let defaults = makeDefaults()
        defaults.set(
            "03ac674216f3e15c761ee1a5e255f067953623c8b388b4459e13f978d7c846f4",
            forKey: "SafetyPIN.Hash"
        )
        XCTAssertNotNil(defaults.string(forKey: "SafetyPIN.Hash"))

        let store = InMemoryPINStore()
        let migratedService = makeService(defaults: defaults, store: store).service

        XCTAssertTrue(migratedService.isConfigured)
        XCTAssertNotNil(store.loadPINHash())
        XCTAssertNil(defaults.string(forKey: "SafetyPIN.Hash"))
        XCTAssertEqual(migratedService.verify(pin: "1234"), .success)
    }

    func testSafetyManagerPreviewEnforcesBalancedModeWhenConfiguredOff() {
        let manager = SafetyManager(policyEngine: SafetyPolicyEngine(), auditStore: nil, nowProvider: Date.init)
        let settings = SettingsModel.default()
        let analysis = URLInputAnalysis(
            rows: [
                URLInputRow(id: UUID(), token: "https://pornhub.com/watch?v=123", state: .valid)
            ],
            readyLinks: ["https://pornhub.com/watch?v=123"],
            invalidLinks: [],
            duplicateLinks: [],
            blockedLinks: []
        )

        let preview = manager.preview(
            analysis: analysis,
            configuredMode: .off,
            policy: settings.safetyPolicy,
            snapshotProvider: { _ in nil }
        )

        XCTAssertTrue(preview.analysis.readyLinks.isEmpty)
        XCTAssertEqual(preview.analysis.blockedLinks, ["https://pornhub.com/watch?v=123"])
        XCTAssertEqual(preview.reasonsByURL["https://pornhub.com/watch?v=123"], "Blocked by adult-domain/content heuristic.")
    }

    func testSafetyManagerRecordAuditAppendsToStore() {
        let fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("safety-audit-tests-\(UUID().uuidString)")
            .appendingPathExtension("json")
        let store = SafetyAuditStore(fileURL: fileURL, maxEntries: 10)
        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        let manager = SafetyManager(
            policyEngine: SafetyPolicyEngine(),
            auditStore: store,
            nowProvider: { fixedNow }
        )

        _ = manager.recordAudit(
            mode: .balanced,
            decision: .block,
            reasonCode: .adultDomainHeuristic,
            domain: "pornhub.com",
            extractorKey: "Generic",
            overrideUsed: false,
            note: "Blocked in test"
        )

        let recent = store.recent(limit: 10)
        XCTAssertEqual(recent.count, 1)
        XCTAssertEqual(recent.first?.timestamp, fixedNow)
        XCTAssertEqual(recent.first?.reasonCode, .adultDomainHeuristic)
    }
}
