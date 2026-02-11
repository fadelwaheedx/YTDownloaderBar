import Foundation

final class AppCommandBus {
    static let shared = AppCommandBus()

    var startDownloadFromClipboard: (() -> Void)?
    var openPanel: (() -> Void)?
    var installMissingTools: (() -> Void)?
    var startDownloadWithURL: ((String) -> Void)?

    private init() {}
}
