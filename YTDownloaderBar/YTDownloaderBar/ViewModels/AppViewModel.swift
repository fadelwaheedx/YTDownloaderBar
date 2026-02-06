import AppKit
import Foundation
import Combine

final class AppViewModel: ObservableObject {
    @Published var currentJob: DownloadJob?
    @Published var lastErrorMessage: String?
    @Published var installState: InstallState = .idle
    @Published var installLastLine: String = ""
    @Published var installDiagnostics: [InstallDiagnosticEntry] = []

    static let openOnboardingNotification = Notification.Name("OpenOnboarding")

    var settingsStore: SettingsStore
    let runner: Runner
    let recentJobs: RecentJobsStore
    let toolLocator: ToolLocator

    private var toolPaths: ToolPaths?
    private var installProcess: Process?
    private var isUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest")
    }

    init(settingsStore: SettingsStore = SettingsStore(), runner: Runner = Runner(), recentJobs: RecentJobsStore = RecentJobsStore(), toolLocator: ToolLocator = ToolLocator()) {
        self.settingsStore = settingsStore
        self.runner = runner
        self.recentJobs = recentJobs
        self.toolLocator = toolLocator
    }

    var installerUIState: InstallerUIState {
        switch installState {
        case .running:
            return .installing
        case .partial(let missing):
            return .partial(missing)
        case .failed(let message):
            return .failed(message)
        case .idle:
            let missing = missingTools()
            return missing.isEmpty ? .hidden : .missing(missing)
        }
    }

    var downloadUIState: DownloadUIState {
        let phase: DownloadUIState.Phase
        switch runner.state {
        case .idle:
            phase = .idle
        case .running:
            phase = runner.progressPercent > 0 ? .downloading : .preparing
        case .success:
            phase = .success
        case .error:
            phase = .error
        case .canceled:
            phase = .canceled
        }
        return DownloadUIState(
            phase: phase,
            progress: runner.progressPercent,
            eta: runner.eta,
            speed: runner.speed,
            lastLine: runner.lastLine,
            isCancelable: runner.state == .running
        )
    }

    func startDownload(urls: [String]) {
        guard !urls.isEmpty else { return }
        if !URLParser.validate(urls) {
            let alert = NSAlert()
            alert.messageText = "Some URLs look invalid"
            alert.informativeText = "Continue anyway?"
            alert.addButton(withTitle: "Continue")
            alert.addButton(withTitle: "Re-enter")
            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                return
            }
        }
        do {
            let tools = try toolLocator.locate()
            self.toolPaths = tools
            var job = JobFactory.makeJob(urls: urls, settings: settingsStore.model)
            try? FileManager.default.createDirectory(atPath: job.outputFolder, withIntermediateDirectories: true)
            currentJob = job
            recentJobs.append(job)
            if !isUITest, job.mediaType == .videoWithAudio, tools.ffmpeg == nil {
                let alert = NSAlert()
                alert.messageText = "ffmpeg not found"
                alert.informativeText = "ffmpeg is recommended for merging video+audio. Continue anyway?"
                alert.addButton(withTitle: "Continue")
                alert.addButton(withTitle: "Cancel")
                if alert.runModal() != .alertFirstButtonReturn { return }
            }

            let logURL = logFileURL(for: job)
            runner.run(job: job, tools: tools, logURL: logURL) { [weak self] result in
                DispatchQueue.main.async {
                    switch result {
                    case .success:
                        if job.openFolderWhenDone {
                            NSWorkspace.shared.open(URL(fileURLWithPath: job.outputFolder))
                        }
                    case .failure(let error):
                        self?.lastErrorMessage = error.localizedDescription
                    }
                }
            }
        } catch {
            lastErrorMessage = error.localizedDescription
            let alert = NSAlert()
            alert.messageText = "Missing dependency"
            alert.informativeText = error.localizedDescription + "\nInstall yt-dlp (and ffmpeg) via Homebrew."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            settingsStore.didCompleteOnboarding = false
            NotificationCenter.default.post(name: AppViewModel.openOnboardingNotification, object: nil)
        }
    }

    func startFromClipboard() {
        let paste = NSPasteboard.general.string(forType: .string) ?? ""
        let urls = URLParser.split(raw: paste)
        startDownload(urls: urls)
    }

    func startFromPasteURLDialog() {
        let alert = NSAlert()
        alert.messageText = "Paste URL(s)"
        alert.informativeText = "Enter one or more URLs (space or newline separated)."
        alert.addButton(withTitle: "Download")
        alert.addButton(withTitle: "Cancel")

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 60))
        textField.stringValue = ""
        alert.accessoryView = textField

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            let urls = URLParser.split(raw: textField.stringValue)
            startDownload(urls: urls)
        }
    }

    func cancel() {
        runner.cancel()
    }

    func logFileURL(for job: DownloadJob) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }

    func viewLog() {
        if let job = currentJob {
            let url = logFileURL(for: job)
            NSWorkspace.shared.open(url)
        }
    }

    func viewInstallLog() {
        NSWorkspace.shared.open(installLogURL())
    }

    func requestOnboarding() {
        NotificationCenter.default.post(name: AppViewModel.openOnboardingNotification, object: nil)
    }

    func installDependencies() {
        installDependencies(mode: .missingOnly)
    }

    private func installLogURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("install.log")
    }
}

extension AppViewModel {
    enum InstallMode {
        case missingOnly
        case silentMissingOnly
    }

    enum InstallState: Equatable {
        case idle
        case running
        case partial([String])
        case failed(String)
    }

    static func installCompletionState(missingTools: [String]) -> InstallState {
        missingTools.isEmpty ? .idle : .partial(missingTools)
    }

    func installDependencies(mode: InstallMode) {
        if installState == .running { return }

        let missing = missingTools()

        guard !missing.isEmpty else {
            let alert = NSAlert()
            alert.messageText = "All tools are already installed"
            alert.informativeText = "Nothing to install."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        guard let brew = toolLocator.locateBrew() else {
            installState = .failed("Homebrew not found")
            appendInstallDiagnostic(level: .error, message: "Homebrew not found", suggestedAction: "Install Homebrew from brew.sh.")
            let alert = NSAlert()
            alert.messageText = "Homebrew not found"
            alert.informativeText = "Install Homebrew first from brew.sh, then retry installing tools."
            alert.addButton(withTitle: "Open brew.sh")
            alert.addButton(withTitle: "Cancel")
            if alert.runModal() == .alertFirstButtonReturn {
                NSWorkspace.shared.open(URL(string: "https://brew.sh")!)
            }
            return
        }

        let command = "brew install " + missing.joined(separator: " ")

        switch mode {
        case .silentMissingOnly:
            openTerminalPrefilled(command: command)
        case .missingOnly:
            runBrewInstall(brewURL: brew, args: ["install"] + missing)
        }
    }

    private func runBrewInstall(brewURL: URL, args: [String]) {
        let process = Process()
        process.executableURL = brewURL
        process.arguments = args
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        installState = .running
        installLastLine = ""
        installDiagnostics = []
        installProcess = process
        appendInstallDiagnostic(level: .info, message: "Running: \(brewURL.path) \(args.joined(separator: " "))", suggestedAction: nil)

        let logURL = installLogURL()
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        let logHandle = try? FileHandle(forWritingTo: logURL)
        logHandle?.seekToEndOfFile()
        if let header = ("===== " + ISO8601DateFormatter().string(from: Date()) + " =====\n").data(using: .utf8) {
            logHandle?.write(header)
        }

        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let output = String(data: data, encoding: .utf8) else { return }
            DispatchQueue.main.async {
                let lines = output.split(separator: "\n")
                if let last = lines.last {
                    let message = String(last)
                    self?.installLastLine = message
                    self?.appendInstallDiagnostic(level: self?.diagnosticLevel(for: message) ?? .info, message: message, suggestedAction: nil)
                }
            }
            logHandle?.write(data)
        }

        do {
            try process.run()
        } catch {
            installState = .failed(error.localizedDescription)
            appendInstallDiagnostic(level: .error, message: error.localizedDescription, suggestedAction: "View install log for details.")
            installProcess = nil
            logHandle?.closeFile()
            return
        }

        process.terminationHandler = { [weak self] proc in
            DispatchQueue.main.async {
                if proc.terminationStatus == 0 {
                    let scan = self?.toolLocator.scan()
                    let missing = [
                        scan?.ytDlp == nil ? "yt-dlp" : nil,
                        scan?.ffmpeg == nil ? "ffmpeg" : nil,
                        scan?.aria2c == nil ? "aria2c" : nil
                    ].compactMap { $0 }
                    self?.installState = AppViewModel.installCompletionState(missingTools: missing)
                    if missing.isEmpty {
                        self?.appendInstallDiagnostic(level: .info, message: "Install finished successfully.", suggestedAction: nil)
                    } else {
                        self?.appendInstallDiagnostic(level: .warning, message: "Install finished but missing: \(missing.joined(separator: ", "))", suggestedAction: "Retry install missing tools.")
                    }
                } else {
                    self?.installState = .failed("brew exited with \(proc.terminationStatus)")
                    self?.appendInstallDiagnostic(level: .error, message: "brew exited with \(proc.terminationStatus)", suggestedAction: "Open install log and retry.")
                }
                self?.installProcess = nil
            }
            logHandle?.closeFile()
        }
    }

    private func openTerminalPrefilled(command: String) {
        let escaped = command
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let scriptSource = """
        tell application "Terminal"
            activate
            if (count of windows) = 0 then reopen
            do script ""
        end tell
        delay 0.2
        tell application "System Events"
            tell process "Terminal"
                keystroke "\(escaped)"
            end tell
        end tell
        """

        if let script = NSAppleScript(source: scriptSource) {
            var error: NSDictionary?
            script.executeAndReturnError(&error)
            if error == nil { return }
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        let alert = NSAlert()
        alert.messageText = "Command copied to clipboard"
        alert.informativeText = "Open Terminal and paste to run:\n\(command)"
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    func openBrewWebsite() {
        if let url = URL(string: "https://brew.sh") {
            NSWorkspace.shared.open(url)
        }
    }

    private func missingTools() -> [String] {
        let scan = toolLocator.scan()
        return [
            scan.ytDlp == nil ? "yt-dlp" : nil,
            scan.ffmpeg == nil ? "ffmpeg" : nil,
            scan.aria2c == nil ? "aria2c" : nil
        ].compactMap { $0 }
    }

    private func appendInstallDiagnostic(level: InstallDiagnosticLevel, message: String, suggestedAction: String?) {
        installDiagnostics.append(
            InstallDiagnosticEntry(level: level, timestamp: Date(), message: message, suggestedAction: suggestedAction)
        )
        if installDiagnostics.count > 300 {
            installDiagnostics.removeFirst(installDiagnostics.count - 300)
        }
    }

    private func diagnosticLevel(for message: String) -> InstallDiagnosticLevel {
        let lower = message.lowercased()
        if lower.contains("error") || lower.contains("failed") {
            return .error
        }
        if lower.contains("warning") || lower.contains("missing") {
            return .warning
        }
        return .info
    }
}
