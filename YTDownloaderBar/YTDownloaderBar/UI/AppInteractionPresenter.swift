import Foundation

struct AppInteractionPresenter {
    func handle(
        _ event: AppInteractionEvent,
        openOnboarding: () -> Void,
        openURL: (URL) -> Void,
        showAlert: (String) -> Void
    ) {
        switch event {
        case .openOnboarding:
            openOnboarding()
        case .openExternalURL(let url):
            openURL(url)
        case .showMissingDependency(let message):
            showAlert(message)
        case .confirmInvalidURLs:
            break
        }
    }
}
