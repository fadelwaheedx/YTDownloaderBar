import Foundation

final class AppCommandBus {
    static let shared = AppCommandBus()

    var startDownloadFromClipboard: (() -> Void)?
    var openPanel: (() -> Void)?
    var installMissingTools: (() -> Void)?
    var runUpdateAll: (() -> Void)?
    var startDownloadWithURL: ((String) -> Void)?
    var runRecoveryAction: (() -> Bool)?
    var readMenuBarStatus: (() -> String)?
    var copyDebugInfo: (() -> Void)?
    var applyLocalRecommendation: (() -> Bool)?
    var readLocalRecommendation: (() -> String)?

    private init() {}
}
