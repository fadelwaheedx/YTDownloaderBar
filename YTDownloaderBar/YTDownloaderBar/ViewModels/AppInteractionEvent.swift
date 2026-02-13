import Foundation

enum AppInteractionEvent: Equatable {
    case openOnboarding
    case confirmInvalidURLs
    case showMissingDependency(message: String)
    case openExternalURL(URL)
}
