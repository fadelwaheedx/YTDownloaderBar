import Foundation

#if canImport(Sparkle)
import Sparkle
#endif

@MainActor
final class AppUpdateService: ObservableObject {
    @Published private(set) var canCheckForUpdates: Bool = false

    #if canImport(Sparkle)
    private var updaterController: SPUStandardUpdaterController?
    #endif

    init(startingUpdater: Bool = true) {
        #if canImport(Sparkle)
        let controller = SPUStandardUpdaterController(
            startingUpdater: startingUpdater,
            updaterDelegate: nil,
            userDriverDelegate: nil
        )
        self.updaterController = controller
        self.canCheckForUpdates = true
        #else
        self.canCheckForUpdates = false
        #endif
    }

    func checkForUpdates() {
        #if canImport(Sparkle)
        updaterController?.updater.checkForUpdates()
        #endif
    }
}
