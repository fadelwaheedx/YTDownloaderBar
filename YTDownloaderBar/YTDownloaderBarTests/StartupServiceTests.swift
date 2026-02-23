import XCTest
@testable import YT_Downloader

final class StartupServiceTests: XCTestCase {
    func testSetEnabledUsesInjectedSetter() {
        var received: Bool?
        let service = StartupService(
            statusProvider: { false },
            setter: {
                received = $0
                return true
            }
        )

        XCTAssertTrue(service.setEnabled(true))
        XCTAssertEqual(received, true)
    }

    func testIsEnabledUsesInjectedStatusProvider() {
        let service = StartupService(statusProvider: { true }, setter: { _ in true })
        XCTAssertTrue(service.isEnabled)
    }

    func testSetEnabledReturnsFalseWhenInjectedSetterFails() {
        var received: Bool?
        let service = StartupService(
            statusProvider: { true },
            setter: {
                received = $0
                return false
            }
        )

        XCTAssertFalse(service.setEnabled(false))
        XCTAssertEqual(received, false)
    }

    func testIsEnabledFallsBackToSystemProviderWhenCustomProviderMissing() {
        let service = StartupService(
            statusProvider: nil,
            setter: { _ in true },
            systemStatusProvider: { true },
            systemSetter: { _ in false }
        )

        XCTAssertTrue(service.isEnabled)
    }

    func testSetEnabledFallsBackToSystemSetterWhenCustomSetterMissing() {
        var received: Bool?
        let service = StartupService(
            statusProvider: { false },
            setter: nil,
            systemStatusProvider: { false },
            systemSetter: {
                received = $0
                return true
            }
        )

        XCTAssertTrue(service.setEnabled(true))
        XCTAssertEqual(received, true)
    }
}
