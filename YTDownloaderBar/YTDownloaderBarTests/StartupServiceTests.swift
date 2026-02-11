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
}
