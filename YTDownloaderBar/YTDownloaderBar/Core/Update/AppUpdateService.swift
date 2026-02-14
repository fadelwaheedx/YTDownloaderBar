import Foundation

#if canImport(Sparkle)
import Sparkle
#endif

@MainActor
final class AppUpdateService: ObservableObject {
    @Published private(set) var canCheckForUpdates: Bool = false
    @Published private(set) var availabilityDescription: String = "Unavailable"

    #if canImport(Sparkle)
    private var updaterController: SPUStandardUpdaterController?
    #endif

    init(startingUpdater: Bool = true, bundle: Bundle = .main) {
        #if canImport(Sparkle)
        guard let configuration = SparkleConfiguration.resolve(from: bundle) else {
            self.canCheckForUpdates = false
            self.availabilityDescription = "Unavailable: set SPARKLE_APPCAST_URL and SPARKLE_PUBLIC_ED_KEY."
            return
        }

        let controller = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.updaterController = controller
        self.canCheckForUpdates = true
        self.availabilityDescription = "Ready (\(configuration.feedURL.host ?? configuration.feedURL.absoluteString))"
        #else
        self.canCheckForUpdates = false
        self.availabilityDescription = "Unavailable: Sparkle package not available."
        #endif
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
        guard canCheckForUpdates else { return }
        updaterController?.updater.checkForUpdates()
        #endif
    }
}

private struct SparkleConfiguration {
    let feedURL: URL

    static func resolve(from bundle: Bundle) -> SparkleConfiguration? {
        guard
            let feedURLString = resolvedValue(for: "SUFeedURL", in: bundle),
            let feedURL = URL(string: feedURLString),
            let scheme = feedURL.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            let publicKey = resolvedValue(for: "SUPublicEDKey", in: bundle),
            let decodedKey = Data(base64Encoded: publicKey),
            decodedKey.count == 32
        else {
            return nil
        }

        return SparkleConfiguration(feedURL: feedURL)
    }

    private static func resolvedValue(for key: String, in bundle: Bundle) -> String? {
        guard let rawValue = bundle.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }

        let value = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        guard !value.hasPrefix("$(") else { return nil }
        guard !value.contains("SPARKLE_") else { return nil }
        return value
    }
}
