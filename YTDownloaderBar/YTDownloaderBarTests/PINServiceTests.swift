import XCTest
@testable import YT_Downloader

final class PINServiceTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        let suite = "PINServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        return defaults
    }

    func testSetPinRequiresAtLeastFourDigits() {
        let service = PINService(defaults: makeDefaults())
        XCTAssertFalse(service.setPIN("12"))
        XCTAssertFalse(service.isConfigured)
        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertTrue(service.isConfigured)
    }

    func testVerifySuccessEnablesOverrideTTL() {
        let defaults = makeDefaults()
        let service = PINService(defaults: defaults, overrideTTL: 60)
        XCTAssertTrue(service.setPIN("1234"))

        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(service.verify(pin: "1234", now: now), .success)
        XCTAssertTrue(service.isOverrideActive(now: now.addingTimeInterval(30)))
        XCTAssertFalse(service.isOverrideActive(now: now.addingTimeInterval(61)))
    }

    func testVerifyInvalidEventuallyLocksOut() {
        let defaults = makeDefaults()
        let service = PINService(defaults: defaults, maxAttempts: 3, lockoutDuration: 120)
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
        let defaults = makeDefaults()
        let service = PINService(defaults: defaults, maxAttempts: 2, lockoutDuration: 10)
        XCTAssertTrue(service.setPIN("1234"))

        _ = service.verify(pin: "9999", now: Date(timeIntervalSince1970: 50))
        _ = service.verify(pin: "9999", now: Date(timeIntervalSince1970: 51))

        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 70)), .success)
    }

    func testVerifyWithoutConfiguredPinReturnsNotConfigured() {
        let service = PINService(defaults: makeDefaults())
        XCTAssertEqual(service.verify(pin: "1234"), .notConfigured)
    }

    func testClearPINRemovesConfigurationAndOverrideState() {
        let defaults = makeDefaults()
        let service = PINService(defaults: defaults, overrideTTL: 120)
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
        let defaults = makeDefaults()
        let service = PINService(defaults: defaults, overrideTTL: 5)
        XCTAssertTrue(service.setPIN("1234"))
        XCTAssertEqual(service.verify(pin: "1234", now: Date(timeIntervalSince1970: 100)), .success)

        let activeRemaining = service.overrideRemaining(now: Date(timeIntervalSince1970: 102))
        XCTAssertNotNil(activeRemaining)
        XCTAssertGreaterThan(activeRemaining ?? 0, 0)

        XCTAssertNil(service.overrideRemaining(now: Date(timeIntervalSince1970: 106)))
        XCTAssertFalse(service.isOverrideActive(now: Date(timeIntervalSince1970: 106)))
    }
}
