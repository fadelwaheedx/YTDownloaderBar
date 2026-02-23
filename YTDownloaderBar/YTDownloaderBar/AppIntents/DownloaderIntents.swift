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
private func resolveAction<T>(
    actionName: String,
    timeout: TimeInterval = 2.0,
    pollIntervalNanoseconds: UInt64 = 100_000_000,
    action: @escaping () -> T?
) async throws -> T {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if let resolved = action() {
            return resolved
        }
        try await Task.sleep(nanoseconds: pollIntervalNanoseconds)
    }
    throw IntentDispatchError.unavailable(action: actionName)
}

@available(macOS 14.0, *)
private func currentStatusTextOrThrow() async throws -> String {
    let statusReader: () -> String = try await resolveAction(actionName: "Read downloader status") {
        AppCommandBus.shared.readMenuBarStatus
    }
    return statusReader()
}

@available(macOS 14.0, *)
private func validatedHTTPURLString(_ raw: String) throws -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard
        let components = URLComponents(string: trimmed),
        let scheme = components.scheme?.lowercased(),
        (scheme == "http" || scheme == "https"),
        components.host != nil
    else {
        throw IntentDispatchError.invalidURL
    }
    return trimmed
}

@available(macOS 14.0, *)
struct DownloadFromClipboardIntent: AppIntent {
    static var title: LocalizedStringResource = "Download from Clipboard"
    static var description = IntentDescription("Starts a download using URLs from your clipboard.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Void = try await resolveAction(actionName: "Clipboard download") {
            AppCommandBus.shared.startDownloadFromClipboard
        }
        await MainActor.run { action() }
        return .result(dialog: IntentDialog("Started clipboard download."))
    }
}

@available(macOS 14.0, *)
struct OpenPanelIntent: AppIntent {
    static var title: LocalizedStringResource = "Open YT Downloader Panel"
    static var description = IntentDescription("Opens the YT Downloader settings panel.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Void = try await resolveAction(actionName: "Open panel") {
            AppCommandBus.shared.openPanel
        }
        await MainActor.run { action() }
        return .result(dialog: IntentDialog("Opened YT Downloader panel."))
    }
}

@available(macOS 14.0, *)
struct InstallMissingToolsIntent: AppIntent {
    static var title: LocalizedStringResource = "Install Missing Tools"
    static var description = IntentDescription("Installs missing managed dependencies from bundled app resources.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Void = try await resolveAction(actionName: "Install missing tools") {
            AppCommandBus.shared.installMissingTools
        }
        await MainActor.run { action() }
        return .result(dialog: IntentDialog("Started tool installation workflow."))
    }
}

@available(macOS 14.0, *)
struct UpdateAllIntent: AppIntent {
    static var title: LocalizedStringResource = "Update All"
    static var description = IntentDescription("Runs one-click app update check plus engine and dependency updates.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Void = try await resolveAction(actionName: "Update all") {
            AppCommandBus.shared.runUpdateAll
        }
        await MainActor.run { action() }
        return .result(dialog: IntentDialog("Started update-all workflow."))
    }
}

@available(macOS 14.0, *)
struct StartDownloadIntent: AppIntent {
    static var title: LocalizedStringResource = "Start Download"
    static var description = IntentDescription("Starts a download for a specific URL.")
    static var openAppWhenRun = true

    @Parameter(title: "URL")
    var url: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let validURL = try validatedHTTPURLString(url)
        let action: (String) -> Void = try await resolveAction(actionName: "Start download") {
            AppCommandBus.shared.startDownloadWithURL
        }
        await MainActor.run { action(validURL) }
        return .result(dialog: IntentDialog("Started download for \(validURL)."))
    }
}

@available(macOS 14.0, *)
struct RecoverDownloaderIntent: AppIntent {
    static var title: LocalizedStringResource = "Recover Downloader"
    static var description = IntentDescription("Runs one-tap recovery for blocked links or failures.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Bool = try await resolveAction(actionName: "Recovery action") {
            AppCommandBus.shared.runRecoveryAction
        }
        let statusBefore = try await currentStatusTextOrThrow()
        let didRecover = await MainActor.run {
            action()
        }
        let statusAfter = try await currentStatusTextOrThrow()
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
        let status = try await currentStatusTextOrThrow()
        return .result(dialog: IntentDialog("Current status: \(status)"))
    }
}

@available(macOS 14.0, *)
struct ApplyLocalRecommendationIntent: AppIntent {
    static var title: LocalizedStringResource = "Apply Local Recommendation"
    static var description = IntentDescription("Applies the local on-device recommendation for preset and output behavior.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Bool = try await resolveAction(actionName: "Apply local recommendation") {
            AppCommandBus.shared.applyLocalRecommendation
        }
        let applied = await MainActor.run { action() }
        if applied {
            return .result(dialog: IntentDialog("Applied local recommendation."))
        }
        return .result(dialog: IntentDialog("No local recommendation is currently available."))
    }
}

@available(macOS 14.0, *)
struct GetLocalRecommendationIntent: AppIntent {
    static var title: LocalizedStringResource = "Get Local Recommendation"
    static var description = IntentDescription("Returns the current local recommendation summary.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let readSummary: () -> String = try await resolveAction(actionName: "Read local recommendation") {
            AppCommandBus.shared.readLocalRecommendation
        }
        let summary = await MainActor.run { readSummary() }
        return .result(dialog: IntentDialog("\(summary)"))
    }
}

@available(macOS 14.0, *)
struct CopyDebugInfoIntent: AppIntent {
    static var title: LocalizedStringResource = "Copy Debug Info"
    static var description = IntentDescription("Copies support diagnostics to the clipboard.")
    static var openAppWhenRun = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let action: () -> Void = try await resolveAction(actionName: "Copy debug info") {
            AppCommandBus.shared.copyDebugInfo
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
        AppShortcut(intent: GetLocalRecommendationIntent(), phrases: ["Get local recommendation in \(.applicationName)"], shortTitle: "Recommendation", systemImageName: "lightbulb")
        AppShortcut(intent: ApplyLocalRecommendationIntent(), phrases: ["Apply local recommendation in \(.applicationName)"], shortTitle: "Apply Recommendation", systemImageName: "sparkles")
        AppShortcut(intent: RecoverDownloaderIntent(), phrases: ["Recover downloader in \(.applicationName)"], shortTitle: "Recover", systemImageName: "wrench.and.screwdriver")
        AppShortcut(intent: GetDownloaderStatusIntent(), phrases: ["Get downloader status in \(.applicationName)"], shortTitle: "Status", systemImageName: "chart.bar")
        AppShortcut(intent: OpenPanelIntent(), phrases: ["Open downloader panel in \(.applicationName)"], shortTitle: "Open Panel", systemImageName: "macwindow")
        AppShortcut(intent: InstallMissingToolsIntent(), phrases: ["Install missing downloader tools in \(.applicationName)"], shortTitle: "Install Tools", systemImageName: "shippingbox")
        AppShortcut(intent: UpdateAllIntent(), phrases: ["Update all downloader components in \(.applicationName)"], shortTitle: "Update All", systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(intent: CopyDebugInfoIntent(), phrases: ["Copy downloader debug info in \(.applicationName)"], shortTitle: "Copy Debug", systemImageName: "doc.on.doc")
    }
}
