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
private func currentStatusTextOrThrow() throws -> String {
    guard let statusReader = AppCommandBus.shared.readMenuBarStatus else {
        throw IntentDispatchError.unavailable(action: "Read downloader status")
    }
    return statusReader()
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
struct RecoverDownloaderIntent: AppIntent {
    static var title: LocalizedStringResource = "Recover Downloader"
    static var description = IntentDescription("Runs one-tap recovery for blocked links or failures.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let action = AppCommandBus.shared.runRecoveryAction else {
            throw IntentDispatchError.unavailable(action: "Recovery action")
        }
        let statusBefore = try currentStatusTextOrThrow()
        let didRecover = await MainActor.run {
            action()
        }
        let statusAfter = try currentStatusTextOrThrow()
        if didRecover {
            return .result(dialog: IntentDialog("Recovery complete. \(statusAfter)"))
        }
        return .result(dialog: IntentDialog("No recovery action was available. Current state: \(statusBefore)."))
    }
}

@available(macOS 14.0, *)
struct GetDownloaderStatusIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Downloader Status"
    static var description = IntentDescription("Returns the current menu bar downloader status.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let status = try currentStatusTextOrThrow()
        return .result(dialog: IntentDialog("Current status: \(status)"))
    }
}

@available(macOS 14.0, *)
struct CopyDebugInfoIntent: AppIntent {
    static var title: LocalizedStringResource = "Copy Debug Info"
    static var description = IntentDescription("Copies support diagnostics to the clipboard.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let action = AppCommandBus.shared.copyDebugInfo else {
            throw IntentDispatchError.unavailable(action: "Copy debug info")
        }
        await MainActor.run { action() }
        return .result(dialog: IntentDialog("Debug information copied to clipboard."))
    }
}

@available(macOS 14.0, *)
struct DownloaderShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: DownloadFromClipboardIntent(), phrases: ["Download from clipboard in \(.applicationName)"], shortTitle: "Clipboard Download", systemImageName: "clipboard")
        AppShortcut(intent: StartDownloadIntent(), phrases: ["Start URL download in \(.applicationName)"], shortTitle: "Start Download", systemImageName: "arrow.down.circle")
        AppShortcut(intent: RecoverDownloaderIntent(), phrases: ["Recover downloader in \(.applicationName)"], shortTitle: "Recover", systemImageName: "wrench.and.screwdriver")
        AppShortcut(intent: GetDownloaderStatusIntent(), phrases: ["Get downloader status in \(.applicationName)"], shortTitle: "Status", systemImageName: "chart.bar")
        AppShortcut(intent: OpenPanelIntent(), phrases: ["Open downloader panel in \(.applicationName)"], shortTitle: "Open Panel", systemImageName: "macwindow")
        AppShortcut(intent: InstallMissingToolsIntent(), phrases: ["Install missing downloader tools in \(.applicationName)"], shortTitle: "Install Tools", systemImageName: "shippingbox")
        AppShortcut(intent: CopyDebugInfoIntent(), phrases: ["Copy downloader debug info in \(.applicationName)"], shortTitle: "Copy Debug", systemImageName: "doc.on.doc")
    }
}
