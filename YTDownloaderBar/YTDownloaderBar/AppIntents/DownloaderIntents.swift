import AppIntents
import Foundation

@available(macOS 14.0, *)
private enum IntentDispatchError: LocalizedError {
    case unavailable(action: String)
    case invalidURL

    var errorDescription: String? {
        switch self {
        case .unavailable(let action):
            return "\(action) is unavailable right now. Open YT Downloader and try again."
        case .invalidURL:
            return "Enter a valid http or https URL."
        }
    }
}

@available(macOS 14.0, *)
struct DownloadFromClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Download from Clipboard"
    static var description = IntentDescription("Starts a download using URLs from your clipboard.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        guard let action = AppCommandBus.shared.startDownloadFromClipboard else {
            throw IntentDispatchError.unavailable(action: "Clipboard download")
        }
        await MainActor.run { action() }
        return .result()
    }
}

@available(macOS 14.0, *)
struct OpenPanelIntent: AppIntent {
    static var title: LocalizedStringResource = "Open YT Downloader Panel"
    static var description = IntentDescription("Opens the YT Downloader settings panel.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        guard let action = AppCommandBus.shared.openPanel else {
            throw IntentDispatchError.unavailable(action: "Open panel")
        }
        await MainActor.run { action() }
        return .result()
    }
}

@available(macOS 14.0, *)
struct InstallMissingToolsIntent: AppIntent {
    static var title: LocalizedStringResource = "Install Missing Tools"
    static var description = IntentDescription("Installs required missing tools using Homebrew.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult {
        guard let action = AppCommandBus.shared.installMissingTools else {
            throw IntentDispatchError.unavailable(action: "Install missing tools")
        }
        await MainActor.run { action() }
        return .result()
    }
}

@available(macOS 14.0, *)
struct StartDownloadIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Download"
    static var description = IntentDescription("Starts a download for a specific URL.")
    static var openAppWhenRun = true

    @Parameter(title: "URL")
    var url: String

    func perform() async throws -> some IntentResult {
        guard let parsed = URL(string: url), let scheme = parsed.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw IntentDispatchError.invalidURL
        }
        guard let action = AppCommandBus.shared.startDownloadWithURL else {
            throw IntentDispatchError.unavailable(action: "Start download")
        }
        await MainActor.run { action(url) }
        return .result()
    }
}

@available(macOS 14.0, *)
struct DownloaderShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DownloadFromClipboardIntent(), phrases: ["Download from clipboard in \(.applicationName)"], shortTitle: "Clipboard Download")
        AppShortcut(intent: StartDownloadIntent(), phrases: ["Start URL download in \(.applicationName)"], shortTitle: "Start Download")
        AppShortcut(intent: OpenPanelIntent(), phrases: ["Open downloader panel in \(.applicationName)"], shortTitle: "Open Panel")
        AppShortcut(intent: InstallMissingToolsIntent(), phrases: ["Install missing downloader tools in \(.applicationName)"], shortTitle: "Install Tools")
    }
}
