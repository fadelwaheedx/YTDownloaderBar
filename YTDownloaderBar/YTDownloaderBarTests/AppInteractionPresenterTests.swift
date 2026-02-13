import XCTest
@testable import YT_Downloader

final class AppInteractionPresenterTests: XCTestCase {
    func testOpenOnboardingEventInvokesOnboardingHandler() {
        let presenter = AppInteractionPresenter()
        var didOpen = false

        presenter.handle(
            .openOnboarding,
            openOnboarding: { didOpen = true },
            openURL: { _ in },
            showAlert: { _ in }
        )

        XCTAssertTrue(didOpen)
    }

    func testOpenExternalURLEventInvokesOpenURLHandler() {
        let presenter = AppInteractionPresenter()
        let expectedURL = URL(string: "https://example.com")!
        var openedURL: URL?

        presenter.handle(
            .openExternalURL(expectedURL),
            openOnboarding: {},
            openURL: { openedURL = $0 },
            showAlert: { _ in }
        )

        XCTAssertEqual(openedURL, expectedURL)
    }

    func testMissingDependencyEventInvokesAlertHandler() {
        let presenter = AppInteractionPresenter()
        var alertMessage: String?

        presenter.handle(
            .showMissingDependency(message: "Missing dependency"),
            openOnboarding: {},
            openURL: { _ in },
            showAlert: { alertMessage = $0 }
        )

        XCTAssertEqual(alertMessage, "Missing dependency")
    }
}
