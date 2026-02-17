import AppKit
import Foundation
import Combine

@MainActor
final class AppViewModel: ObservableObject {
    @Published var currentJob: DownloadJob?
    @Published var lastErrorMessage: String?
    @Published var lastErrorCategory: DownloadErrorCategory?
    @Published var selectedPreset: SmartPreset = .balanced
    @Published var installState: InstallState = .idle
    @Published var installLastLine: String = ""
    @Published var installDiagnostics: [InstallDiagnosticEntry] = []
    @Published var queueItems: [QueueItem] = []
    @Published var isQueueRunning = false
    @Published private(set) var isQueuePaused = false
    @Published private(set) var latestInputAnalysis: URLInputAnalysis = .empty
    @Published private(set) var localRecommendation: LocalRecommendation?
    @Published var pendingInteractionEvent: AppInteractionEvent?
    @Published private(set) var appUpdateReady: Bool = false
    @Published private(set) var appUpdateStatus: String = "Unavailable"
    @Published private(set) var engineVersion: String = "system"
    @Published private(set) var engineUpdateStatus: String = "Not checked"
    @Published private(set) var engineUpdateConfigured: Bool = true
    @Published private(set) var siteCapabilities: SiteCapabilitySnapshot = .unknown
    @Published private(set) var preflightInProgress: Bool = false
    @Published private(set) var largePlaylistConfirmationRequired: Bool = false

    static let openOnboardingNotification = Notification.Name("OpenOnboarding")

    var settingsStore: SettingsStore
    let runner: Runner
    let recentJobs: RecentJobsStore
    let toolLocator: ToolLocator
    let startupService: StartupService
    let shortcutService: ShortcutService
    let appUpdateService: AppUpdateService
    private let engineUpdateService: EngineUpdating?
    private let engineInstallCoordinator = EngineInstallCoordinator()
    private let alertPresenter: @MainActor (String, String) -> Void
    private let nowProvider: () -> Date
    private let automaticEngineChecksEnabled: Bool
    private let usesDefaultEngineUpdater: Bool
    private let preflightService: SitePreflighting

    private var toolPaths: ToolPaths?
    private var installProcess: Process?
    private var installDiagnosticsService: InstallDiagnosticsService?
    private var queuedJobsByID: [UUID: DownloadJob] = [:]
    private let jobStore: DownloadJobStore?
    private var queueScheduler: QueueScheduler?
    private var pendingEngineRelease: EngineReleaseDescriptor?
    private var pendingEngineChannel: EngineChannel?
    private var activeQueueID: UUID?
    private var preflightTask: Task<Void, Never>?
    private var preflightURLToken: String?
    private var hasConfirmedLargePlaylistStart = false
    private var allowBalancedOverrideForNextStart = false
    private var stopQueueAfterCurrent = false
    private var cancellables = Set<AnyCancellable>()
    private var hasPersistedPostProcessingForActiveJob = false
    private var cachedToolScan: (timestamp: Date, scan: ToolScan)?
    private static let toolScanCacheTTL: TimeInterval = 2
    private typealias ToolScan = (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)
    private var isUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest")
    }

    private struct DefaultJobStoreResolution {
        let store: DownloadJobStore?
        let errorMessage: String?
    }

    init(
        settingsStore: SettingsStore = SettingsStore(),
        runner: Runner = Runner(),
        recentJobs: RecentJobsStore = RecentJobsStore(),
        toolLocator: ToolLocator = ToolLocator(),
        startupService: StartupService = StartupService(),
        shortcutService: ShortcutService = ShortcutService(),
        appUpdateService: AppUpdateService? = nil,
        engineUpdateService: EngineUpdating? = nil,
        preflightService: SitePreflighting = SitePreflightService(),
        enableAutomaticEngineChecks: Bool = true,
        jobStore: DownloadJobStore? = nil,
        nowProvider: @escaping () -> Date = Date.init,
        alertPresenter: @escaping @MainActor (String, String) -> Void = AppViewModel.defaultAlertPresenter
    ) {
        self.settingsStore = settingsStore
        self.runner = runner
        self.recentJobs = recentJobs
        self.toolLocator = toolLocator
        self.startupService = startupService
        self.shortcutService = shortcutService
        let resolvedAppUpdateService = appUpdateService ?? AppUpdateService(startingUpdater: false)
        let defaultJobStoreResolution: DefaultJobStoreResolution
        if let jobStore {
            defaultJobStoreResolution = DefaultJobStoreResolution(store: jobStore, errorMessage: nil)
        } else {
            defaultJobStoreResolution = AppViewModel.makeDefaultJobStore()
        }
        let resolvedJobStore = defaultJobStoreResolution.store
        self.appUpdateService = resolvedAppUpdateService
        self.jobStore = resolvedJobStore
        self.queueScheduler = resolvedJobStore.map(QueueScheduler.init)
        self.nowProvider = nowProvider
        self.alertPresenter = alertPresenter
        self.automaticEngineChecksEnabled = enableAutomaticEngineChecks
        self.usesDefaultEngineUpdater = engineUpdateService == nil
        self.engineUpdateService = engineUpdateService ?? AppViewModel.makeEngineUpdateService(installCoordinator: engineInstallCoordinator)
        self.preflightService = preflightService
        self.settingsStore.model.startAtLogin = startupService.isEnabled
        self.appUpdateReady = resolvedAppUpdateService.canCheckForUpdates
        self.appUpdateStatus = resolvedAppUpdateService.availabilityDescription
        self.engineVersion = AppViewModel.detectBundledEngineVersion(
            channel: settingsStore.model.engineChannel,
            installCoordinator: engineInstallCoordinator
        )
        updateEngineUpdateConfiguration(for: settingsStore.model.engineChannel)
        self.stopQueueAfterCurrent = settingsStore.model.pauseQueueAfterCurrent
        self.isQueuePaused = settingsStore.model.pauseQueueAfterCurrent
        restorePersistedQueue()
        cleanupTemporaryArtifactsOnLaunch()
        bindRunnerState()
        bindSettingsState()
        refreshLocalRecommendation()
        if let errorMessage = defaultJobStoreResolution.errorMessage {
            self.lastErrorMessage = errorMessage
            self.lastErrorCategory = .disk
        }
        if !isQueuePaused {
            startNextQueuedJobIfNeeded()
        } else {
            isQueueRunning = false
        }
        if self.automaticEngineChecksEnabled,
           self.settingsStore.model.checkForUpdatesAutomatically,
           self.settingsStore.model.engineUpdatePolicy == .autoCheckPromptApply {
            triggerEngineUpdateCheck()
        }
    }

    deinit {
        preflightTask?.cancel()
    }

    var installerUIState: InstallerUIState {
        let missingRequired = missingRequiredTools()
        let missingOptional = missingOptionalTools()
        switch installState {
        case .running:
            return .installing
        case .partial(let missing):
            return .partialRequired(missing)
        case .failed(let message):
            return .failed(message)
        case .idle:
            if !missingRequired.isEmpty {
                return .missingRequired(missingRequired)
            }
            if !missingOptional.isEmpty {
                return .advisoryOptional(missingOptional)
            }
            return .hidden
        }
    }

    var installerActionSet: InstallerActionSet {
        if !missingRequiredTools().isEmpty {
            return .blockingRequired
        }
        switch installerUIState {
        case .hidden:
            return .hidden
        case .advisoryOptional, .installing, .failed:
            return .advisoryOptional
        case .missingRequired, .partialRequired:
            return .blockingRequired
        }
    }

    var installerBlocksPrimaryWorkflow: Bool {
        installerActionSet == .blockingRequired
    }

    var downloadUIState: DownloadUIState {
        let phase: DownloadUIState.Phase
        switch runner.state {
        case .idle:
            phase = .idle
        case .running:
            switch runner.activityPhase {
            case .preparing:
                phase = .preparing
            case .downloading:
                phase = .downloading
            case .postProcessing:
                phase = .postProcessing
            }
        case .canceling:
            phase = .canceling
        case .success:
            phase = .success
        case .error:
            phase = .error
        case .canceled:
            phase = .canceled
        }

        let phaseText: String
        switch phase {
        case .idle:
            phaseText = "Idle"
        case .preparing:
            phaseText = "Preparing"
        case .downloading:
            phaseText = "Downloading"
        case .postProcessing:
            phaseText = "Post-processing"
        case .canceling:
            phaseText = "Canceling..."
        case .success:
            phaseText = "Done"
        case .error:
            phaseText = "Failed"
        case .canceled:
            phaseText = "Canceled"
        }

        return DownloadUIState(
            phase: phase,
            progress: runner.progressPercent,
            eta: runner.eta,
            speed: runner.speed,
            lastLine: runner.lastLine,
            isCancelable: runner.state == .running,
            phaseText: phaseText
        )
    }

    var menuBarGlanceState: MenuBarGlanceState {
        if let category = lastErrorCategory {
            let title = errorCategoryTitle(category)
            return MenuBarGlanceState(
                phase: .needsAttention,
                shortText: "Attention",
                detailText: "Needs Attention: \(title)",
                recoveryTitle: errorActionTitle(category)
            )
        }

        if queueFailedCount > 0 {
            let suffix = queueFailedCount == 1 ? "item" : "items"
            return MenuBarGlanceState(
                phase: .needsAttention,
                shortText: "Attention",
                detailText: "Needs Attention: \(queueFailedCount) \(suffix) failed",
                recoveryTitle: "Retry Failed"
            )
        }

        let uiState = downloadUIState
        let isDownloading =
            uiState.phase == .preparing ||
            uiState.phase == .downloading ||
            uiState.phase == .postProcessing ||
            uiState.phase == .canceling ||
            queueRunningCount > 0

        if isDownloading {
            let shortText: String
            if uiState.phase == .downloading && uiState.progress > 0 {
                shortText = "\(Int(uiState.progress.rounded()))%"
            } else if uiState.phase == .canceling {
                shortText = "Stop..."
            } else {
                shortText = "DL"
            }
            return MenuBarGlanceState(
                phase: .downloading,
                shortText: shortText,
                detailText: "Downloading: \(uiState.phaseText)",
                recoveryTitle: uiState.isCancelable ? "Cancel Download" : nil
            )
        }

        let blockedCount = settingsStore.model.safetyMode == .off ? 0 : latestInputAnalysis.blockedLinks.count
        if blockedCount > 0 {
            let suffix = blockedCount == 1 ? "URL" : "URLs"
            let canRecover = !latestInputAnalysis.readyLinks.isEmpty
            return MenuBarGlanceState(
                phase: .blocked,
                shortText: "Blocked \(blockedCount)",
                detailText: "Blocked: \(blockedCount) adult \(suffix)",
                recoveryTitle: canRecover ? "Download Allowed URLs" : "Open Panel"
            )
        }

        if isQueuePaused, queueReadyCount > 0 {
            let suffix = queueReadyCount == 1 ? "item" : "items"
            return MenuBarGlanceState(
                phase: .idle,
                shortText: "Paused",
                detailText: "Queue paused: \(queueReadyCount) \(suffix) pending",
                recoveryTitle: "Resume Queue"
            )
        }

        return .idle
    }

    var localRecommendationSummary: String {
        guard let localRecommendation else {
            return "No local recommendation available."
        }
        return "Suggested \(localRecommendation.preset.title), \(localRecommendation.mediaType == .audioOnly ? "audio-only" : "video+audio"), based on \(localRecommendation.sampleSize) local jobs."
    }

    var whatWillHappenSummary: String {
        if preflightInProgress {
            return "Inspecting URL capabilities..."
        }
        if siteCapabilities.isLive {
            return "Live stream"
        }
        if siteCapabilities.isPlaylistDetected {
            let countPart: String
            if let count = siteCapabilities.playlistCount {
                countPart = "\(count) items"
            } else {
                countPart = "unknown size"
            }
            switch settingsStore.model.playlistMode {
            case .single:
                return "Playlist detected (\(countPart)) - Single item"
            case .full:
                return "Playlist detected (\(countPart)) - Full playlist"
            case .range:
                let start = max(1, settingsStore.model.playlistStart ?? 1)
                let end = max(start, settingsStore.model.playlistEnd ?? start)
                return "Playlist detected (\(countPart)) - Range \(start)-\(end)"
            }
        }
        return "Single video"
    }

    var largePlaylistWarningText: String? {
        guard siteCapabilities.isPlaylistDetected, settingsStore.model.playlistMode == .full, let count = siteCapabilities.playlistCount else {
            return nil
        }
        if count > 200 {
            return "Very large playlist (\(count) items). Confirm before starting."
        }
        if count > 50 {
            return "Large playlist (\(count) items). Consider using range mode."
        }
        return nil
    }

    func confirmLargePlaylistDownload() {
        hasConfirmedLargePlaylistStart = true
        updateLargePlaylistRequirement()
    }

    func requestBalancedOverrideOnce() {
        guard settingsStore.model.safetyMode == .balanced else { return }
        allowBalancedOverrideForNextStart = true
    }

    @discardableResult
    func performMenuBarRecoveryAction(openPanel: (() -> Void)? = nil) -> Bool {
        switch menuBarGlanceState.phase {
        case .needsAttention:
            if let category = lastErrorCategory {
                performErrorAction(for: category)
                return true
            }
            if queueFailedCount > 0 {
                retryAllFailed()
                return true
            }
            openPanel?()
            return false
        case .downloading:
            if downloadUIState.isCancelable {
                cancel()
                return true
            }
            openPanel?()
            return false
        case .blocked:
            if !latestInputAnalysis.readyLinks.isEmpty {
                startDownload(urls: latestInputAnalysis.readyLinks)
                return true
            }
            openPanel?()
            return false
        case .idle:
            if isQueuePaused && queueReadyCount > 0 {
                resumeQueue()
                return true
            }
            openPanel?()
            return false
        }
    }

    func urlInputAnalysis(raw: String) -> URLInputAnalysis {
        URLParser.analyze(raw: raw)
    }

    func syncInputAnalysis(raw: String) {
        let analysis = URLParser.analyze(raw: raw)
        if analysis.readyLinks.first != preflightURLToken {
            hasConfirmedLargePlaylistStart = false
        }
        latestInputAnalysis = analysis
        triggerPreflightIfNeeded(for: analysis)
        updateLargePlaylistRequirement()
    }

    private func triggerPreflightIfNeeded(for analysis: URLInputAnalysis) {
        guard let firstURL = analysis.readyLinks.first else {
            preflightTask?.cancel()
            preflightTask = nil
            preflightURLToken = nil
            preflightInProgress = false
            siteCapabilities = .unknown
            largePlaylistConfirmationRequired = false
            return
        }
        guard firstURL != preflightURLToken || siteCapabilities.confidence == .unknown else {
            return
        }
        preflightTask?.cancel()
        preflightURLToken = firstURL
        preflightInProgress = true

        let scanned = toolLocator.scan()
        let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        let ytDlpURL = FileManager.default.isExecutableFile(atPath: managedURL.path) ? managedURL : scanned.ytDlp
        preflightTask = Task { [weak self] in
            guard let self else { return }
            let snapshot = await preflightService.probe(url: firstURL, ytDlpURL: ytDlpURL)
            await MainActor.run {
                guard self.preflightURLToken == firstURL else { return }
                self.siteCapabilities = snapshot
                self.preflightInProgress = false
                if snapshot.isPlaylistDetected, self.settingsStore.model.playlistMode == .single {
                    self.settingsStore.model.playlistMode = .full
                }
                self.updateLargePlaylistRequirement()
            }
        }
    }

    private func updateLargePlaylistRequirement() {
        let playlistCount = siteCapabilities.playlistCount ?? 0
        largePlaylistConfirmationRequired =
            siteCapabilities.isPlaylistDetected &&
            settingsStore.model.playlistMode == .full &&
            playlistCount > 50 &&
            !hasConfirmedLargePlaylistStart
    }

    func startDownload(urls: [String]) {
        guard !urls.isEmpty else {
            latestInputAnalysis = .empty
            return
        }
        lastErrorMessage = nil
        lastErrorCategory = nil
        pendingInteractionEvent = nil

        let analysis = URLParser.analyze(tokens: urls)
        latestInputAnalysis = analysis
        triggerPreflightIfNeeded(for: analysis)
        updateLargePlaylistRequirement()
        let bypassBlocked = settingsStore.model.safetyMode == .off || allowBalancedOverrideForNextStart
        let effectiveBlockedLinks = bypassBlocked ? [] : analysis.blockedLinks
        let effectiveReadyLinks = analysis.readyLinks + (bypassBlocked ? analysis.blockedLinks : [])

        guard !effectiveReadyLinks.isEmpty else {
            if !effectiveBlockedLinks.isEmpty && analysis.invalidLinks.isEmpty {
                pendingInteractionEvent = .showMissingDependency(
                    message: "All URLs are blocked. Adult-content websites are blocked in this app. Enter non-adult http(s) URLs."
                )
            } else if effectiveBlockedLinks.isEmpty {
                pendingInteractionEvent = .showMissingDependency(
                    message: "No valid URLs found. Enter at least one valid http(s) URL."
                )
            } else {
                pendingInteractionEvent = .showMissingDependency(
                    message: "No allowed URLs found. Invalid or blocked URLs cannot be queued. Enter at least one valid non-adult http(s) URL."
                )
            }
            return
        }

        if !analysis.invalidLinks.isEmpty || !effectiveBlockedLinks.isEmpty {
            pendingInteractionEvent = .confirmInvalidURLs
            return
        }
        if largePlaylistConfirmationRequired {
            pendingInteractionEvent = .showMissingDependency(
                message: largePlaylistWarningText ?? "Large playlist confirmation is required before starting."
            )
            return
        }
        do {
            let tools = try toolLocator.locate()
            let preferredTools = applyManagedEnginePreference(tools: tools)
            self.toolPaths = preferredTools
            let autoStart = settingsStore.model.jobStartPolicy == .autoAfterValidation
            enqueue(urls: effectiveReadyLinks, tools: preferredTools, autoStart: autoStart)
            allowBalancedOverrideForNextStart = false
        } catch {
            lastErrorMessage = error.localizedDescription
            lastErrorCategory = .missingTool
            settingsStore.didCompleteOnboarding = false
            pendingInteractionEvent = .openOnboarding
        }
    }

    var queueFailedCount: Int {
        queueItems.filter { $0.state == .failed }.count
    }

    var queueReadyCount: Int {
        queueItems.filter { $0.state == .queued }.count
    }

    var queueRunningCount: Int {
        queueItems.filter { $0.state == .running || $0.state == .canceling }.count
    }

    var queuedPayloadCount: Int {
        queuedJobsByID.count
    }

    func retryQueueItem(_ itemID: UUID) {
        guard let index = queueItems.firstIndex(where: { $0.id == itemID }) else { return }
        guard queueItems[index].state == .failed || queueItems[index].state == .canceled else { return }
        queueItems[index].state = .queued
        queueItems[index].lastErrorMessage = nil
        persistQueueMutation(action: "retry-item") {
            try queueScheduler?.markQueuedIfAvailable(jobID: itemID)
        }
        stopQueueAfterCurrent = false
        isQueuePaused = false
        settingsStore.model.pauseQueueAfterCurrent = false
        isQueueRunning = true
        startNextQueuedJobIfNeeded()
    }

    func retryAllFailed() {
        for index in queueItems.indices where queueItems[index].state == .failed {
            queueItems[index].state = .queued
            queueItems[index].lastErrorMessage = nil
            let queueItemID = queueItems[index].id
            persistQueueMutation(action: "retry-all-failed") {
                try queueScheduler?.markQueuedIfAvailable(jobID: queueItemID)
            }
        }
        stopQueueAfterCurrent = false
        isQueuePaused = false
        settingsStore.model.pauseQueueAfterCurrent = false
        if queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling }) {
            isQueueRunning = true
        }
        startNextQueuedJobIfNeeded()
    }

    func removeQueueItem(_ itemID: UUID) {
        if activeQueueID == itemID,
           queueItems.contains(where: { $0.id == itemID && ($0.state == .running || $0.state == .canceling) }) {
            runner.cancel()
            activeQueueID = nil
            persistQueueMutation(action: "remove-active-item") {
                try queueScheduler?.markCanceled(jobID: itemID)
            }
            queueItems.removeAll { $0.id == itemID }
            queuedJobsByID[itemID] = nil
            stopQueueAfterCurrent = false
            isQueuePaused = false
            settingsStore.model.pauseQueueAfterCurrent = false
            isQueueRunning = queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling })
            startNextQueuedJobIfNeeded()
            return
        }
        persistQueueMutation(action: "remove-item") {
            try queueScheduler?.markCanceled(jobID: itemID)
        }
        queueItems.removeAll { $0.id == itemID }
        queuedJobsByID[itemID] = nil
        if activeQueueID == itemID {
            activeQueueID = nil
        }
        isQueueRunning = queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling })
        if !isQueueRunning {
            stopQueueAfterCurrent = false
            isQueuePaused = false
            settingsStore.model.pauseQueueAfterCurrent = false
        }
    }

    func applySmartPreset(_ preset: SmartPreset) {
        selectedPreset = preset
        switch preset {
        case .fast:
            settingsStore.model.mediaType = .videoWithAudio
            settingsStore.model.videoQuality = .max720
            settingsStore.model.outputRecipe = .defaultVideo
            settingsStore.model.performanceProfile = .batterySaver
            settingsStore.model.concurrentDownloads = 1
            settingsStore.model.fragments = 4
            settingsStore.model.rateLimit = "2M"
        case .balanced:
            settingsStore.model.mediaType = .videoWithAudio
            settingsStore.model.videoQuality = .max1080
            settingsStore.model.outputRecipe = .defaultVideo
            settingsStore.model.performanceProfile = .balanced
            settingsStore.model.concurrentDownloads = 2
            settingsStore.model.fragments = 16
            settingsStore.model.rateLimit = nil
        case .bestQuality:
            settingsStore.model.mediaType = .videoWithAudio
            settingsStore.model.videoQuality = .best
            settingsStore.model.outputRecipe = .defaultVideo
            settingsStore.model.performanceProfile = .highThroughput
            settingsStore.model.concurrentDownloads = 3
            settingsStore.model.fragments = 24
            settingsStore.model.rateLimit = nil
        case .audioOnly:
            settingsStore.model.mediaType = .audioOnly
            settingsStore.model.audioFormat = .mp3
            settingsStore.model.outputRecipe = .defaultAudio
            settingsStore.model.performanceProfile = .balanced
            settingsStore.model.concurrentDownloads = 2
            settingsStore.model.fragments = 12
        }
    }

    @discardableResult
    func applyLocalRecommendation() -> Bool {
        guard let recommendation = localRecommendation else { return false }
        applySmartPreset(recommendation.preset)
        settingsStore.model.mediaType = recommendation.mediaType
        if recommendation.outputFolder != "<redacted>" && !recommendation.outputFolder.isEmpty {
            settingsStore.model.outputFolder = recommendation.outputFolder
        }
        return true
    }

    func presetArgumentSummary(_ preset: SmartPreset) -> String {
        switch preset {
        case .fast:
            return "--format 720p --battery-saver --concurrent-fragments 4 --limit-rate 2M"
        case .balanced:
            return "--format 1080p --balanced --concurrent-fragments 16 --parallel 2"
        case .bestQuality:
            return "--format best --high-throughput --concurrent-fragments 24 --parallel 3"
        case .audioOnly:
            return "--extract-audio --audio-format mp3 --balanced --parallel 2"
        }
    }

    func errorCategoryTitle(_ category: DownloadErrorCategory) -> String {
        switch category {
        case .auth:
            return "Authentication issue"
        case .network:
            return "Network issue"
        case .extractor:
            return "Extractor issue"
        case .disk:
            return "Disk issue"
        case .postprocess:
            return "Post-processing issue"
        case .missingTool:
            return "Missing tool"
        case .unknown:
            return "Unexpected error"
        }
    }

    func errorActionTitle(_ category: DownloadErrorCategory) -> String {
        switch category {
        case .auth:
            return "Open cookie help"
        case .network:
            return "Retry with fewer connections"
        case .extractor:
            return "Update engine now"
        case .disk:
            return "Open output folder"
        case .postprocess:
            return "Open support bundle"
        case .missingTool:
            return "Fix tools"
        case .unknown:
            return "Open support bundle"
        }
    }

    func performErrorAction(for category: DownloadErrorCategory) {
        switch category {
        case .auth:
            NSWorkspace.shared.open(URL(string: "https://github.com/yt-dlp/yt-dlp/wiki/FAQ#how-do-i-pass-cookies-to-yt-dlp")!)
        case .network:
            settingsStore.model.concurrentDownloads = 1
            settingsStore.model.fragments = min(settingsStore.model.fragments, 8)
            settingsStore.model.aria2cConnections = min(settingsStore.model.aria2cConnections, 4)
        case .extractor:
            Task { await checkForEngineUpdate() }
        case .disk:
            NSWorkspace.shared.open(URL(fileURLWithPath: settingsStore.model.outputFolder))
        case .postprocess:
            if let bundle = exportSupportBundle() {
                NSWorkspace.shared.open(bundle)
            }
        case .missingTool:
            requestOnboarding()
            installDependencies(mode: .missingOnly)
        case .unknown:
            if let bundle = exportSupportBundle() {
                NSWorkspace.shared.open(bundle)
            } else {
                viewLog()
            }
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

    @discardableResult
    func updateStartAtLogin(_ enabled: Bool) -> Bool {
        let success = startupService.setEnabled(enabled)
        settingsStore.model.startAtLogin = startupService.isEnabled
        if !success {
            alertPresenter(
                "Could not update Login Item",
                "macOS rejected the start-at-login request. Check System Settings > General > Login Items."
            )
        }
        return success
    }

    func pauseAfterCurrent() {
        stopQueueAfterCurrent = true
        isQueuePaused = true
        settingsStore.model.pauseQueueAfterCurrent = true
        if activeQueueID == nil {
            isQueueRunning = false
        }
    }

    func resumeQueue() {
        stopQueueAfterCurrent = false
        isQueuePaused = false
        settingsStore.model.pauseQueueAfterCurrent = false
        if queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling }) {
            isQueueRunning = true
        }
        startNextQueuedJobIfNeeded()
    }

    func cancel() {
        stopQueueAfterCurrent = true
        isQueuePaused = false
        settingsStore.model.pauseQueueAfterCurrent = false
        isQueueRunning = false
        if let activeQueueID, let index = queueItems.firstIndex(where: { $0.id == activeQueueID }) {
            queueItems[index].state = .canceling
            persistQueueMutation(action: "cancel-active") {
                try queueScheduler?.markCanceled(jobID: activeQueueID)
            }
        }
        runner.cancel()
    }

    func logFileURL(for job: DownloadJob) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }

    func viewLog() {
        let job = currentJob ?? DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        let url = logFileURL(for: job)
        NSWorkspace.shared.open(url)
    }

    func viewInstallLog() {
        NSWorkspace.shared.open(installLogURL())
    }

    func copyDebugInfoToClipboard() {
        let payload = debugInfoPayload()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload, forType: .string)
    }

    @discardableResult
    func exportSupportBundle() -> URL? {
        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("YTDownloaderBar-Support-\(timestamp)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let debugURL = directory.appendingPathComponent("debug-info.txt")
            try debugInfoPayload().write(to: debugURL, atomically: true, encoding: .utf8)

            let installLog = installLogURL()
            if FileManager.default.fileExists(atPath: installLog.path) {
                let copyURL = directory.appendingPathComponent("install.log")
                try copyLogForSupportBundle(from: installLog, to: copyURL)
            }

            if let currentJob {
                let runLog = logFileURL(for: currentJob)
                if FileManager.default.fileExists(atPath: runLog.path) {
                    let copyURL = directory.appendingPathComponent("yt-dlp.log")
                    try copyLogForSupportBundle(from: runLog, to: copyURL)
                }
            }
            return directory
        } catch {
            return nil
        }
    }

    private func copyLogForSupportBundle(from sourceURL: URL, to destinationURL: URL) throws {
        if !settingsStore.model.hidePersonalInformation {
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try? FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.copyItem(at: sourceURL, to: destinationURL)
            return
        }

        let text = (try? String(contentsOf: sourceURL, encoding: .utf8)) ?? ""
        let sanitized = sanitizeSensitiveText(text)
        try sanitized.write(to: destinationURL, atomically: true, encoding: .utf8)
    }

    func requestOnboarding() {
        NotificationCenter.default.post(name: AppViewModel.openOnboardingNotification, object: nil)
    }

    func checkForAppUpdates() {
        appUpdateStatus = appUpdateService.availabilityDescription
        appUpdateService.checkForUpdates()
    }

    func triggerEngineUpdateCheck() {
        Task { await checkForEngineUpdate() }
    }

    func triggerEngineUpdateApply() {
        Task { await applyPendingEngineUpdate() }
    }

    private func checkForEngineUpdate() async {
        guard let engineUpdateService else {
            engineUpdateConfigured = false
            engineUpdateStatus = "Engine updater unavailable"
            return
        }
        let selectedChannel = settingsStore.model.engineChannel
        updateEngineUpdateConfiguration(for: selectedChannel, resetStatus: false)
        guard engineUpdateConfigured else {
            return
        }
        engineUpdateStatus = "Checking engine updates..."
        do {
            let etag = try jobStore?.fetchEngineETag(channel: selectedChannel)
            let result = try await engineUpdateService.checkLatestRelease(channel: selectedChannel, etag: etag)
            switch result {
            case .upToDate(let refreshedETag):
                pendingEngineRelease = nil
                pendingEngineChannel = nil
                if let refreshedETag {
                    try? jobStore?.upsertEngineUpdateState(
                        channel: selectedChannel,
                        version: engineVersion,
                        etag: refreshedETag
                    )
                }
                engineUpdateStatus = "Engine is up to date"
            case .updateAvailable(let descriptor):
                pendingEngineRelease = descriptor
                pendingEngineChannel = selectedChannel
                engineUpdateStatus = "Engine update available (\(selectedChannel.rawValue)): \(descriptor.version)"
            }
        } catch EngineUpdateError.manifestUnconfigured(let channel) {
            engineUpdateConfigured = false
            pendingEngineRelease = nil
            pendingEngineChannel = nil
            engineUpdateStatus = "Engine updates are not configured for \(channel.rawValue) in this build."
        } catch EngineUpdateError.throttled(let retryAfter) {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            if let retryAfter {
                engineUpdateStatus = "Engine update check throttled. Retry in \(Int(retryAfter.rounded()))s."
            } else {
                engineUpdateStatus = "Engine update check throttled"
            }
        } catch {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            engineUpdateStatus = "Engine update check failed"
        }
    }

    private func applyPendingEngineUpdate() async {
        guard let engineUpdateService,
              let release = pendingEngineRelease,
              let pendingChannel = pendingEngineChannel
        else {
            engineUpdateStatus = "No pending engine update"
            return
        }
        let selectedChannel = settingsStore.model.engineChannel
        updateEngineUpdateConfiguration(for: selectedChannel, resetStatus: false)
        guard engineUpdateConfigured else {
            return
        }
        guard pendingChannel == selectedChannel else {
            engineUpdateStatus = "Pending update is for \(pendingChannel.rawValue). Re-check \(selectedChannel.rawValue)."
            return
        }
        engineUpdateStatus = "Installing engine update..."
        do {
            _ = try await engineUpdateService.applyUpdate(release, channel: pendingChannel)
            pendingEngineRelease = nil
            pendingEngineChannel = nil
            engineVersion = release.version
            engineUpdateStatus = "Engine updated to \(release.version)"
            try? jobStore?.upsertEngineUpdateState(
                channel: pendingChannel,
                version: release.version,
                etag: release.etag
            )
        } catch EngineUpdateError.manifestUnconfigured(let channel) {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            engineUpdateConfigured = false
            engineUpdateStatus = "Engine updates are not configured for \(channel.rawValue) in this build."
        } catch EngineUpdateError.verificationFailed {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            engineUpdateStatus = "Engine update rejected (manifest verification failed)"
        } catch EngineUpdateError.healthCheckFailed {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            engineUpdateStatus = "Engine update failed health checks and was rolled back"
        } catch {
            incrementTelemetryCounterIfEnabled(named: "engine_update_failure")
            engineUpdateStatus = "Engine update failed"
        }
    }

    private func applyManagedEnginePreference(tools: ToolPaths) -> ToolPaths {
        let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        guard FileManager.default.isExecutableFile(atPath: managedURL.path) else {
            return tools
        }
        return ToolPaths(ytDlp: managedURL, ffmpeg: tools.ffmpeg, aria2c: tools.aria2c)
    }

    private func restorePersistedQueue() {
        guard let stored = try? jobStore?.fetchPendingJobs() else { return }
        var restoredItems: [QueueItem] = []
        for item in stored {
            var restoredJob = item.job
            if isLegacyRedactedPersistedJob(restoredJob) {
                let restoreMessage = "Job cannot be resumed from redacted payload. Requeue the original URL."
                try? jobStore?.updateState(jobID: restoredJob.id, state: .failed, lastError: restoreMessage)
                restoredItems.append(
                    QueueItem(
                        id: restoredJob.id,
                        url: "",
                        outputFolder: settingsStore.model.outputFolder,
                        createdAt: restoredJob.createdAt,
                        attemptCount: item.attemptCount,
                        state: .failed,
                        lastErrorMessage: restoreMessage
                    )
                )
                continue
            }
            if restoredJob.redactedSecretsForPersistence == true {
                let restoreMessage = "Job cannot resume because sensitive credentials were excluded from persistence. Requeue and re-enter credentials."
                try? jobStore?.updateState(jobID: restoredJob.id, state: .failed, lastError: restoreMessage)
                restoredItems.append(
                    QueueItem(
                        id: restoredJob.id,
                        url: restoredJob.urls.first ?? "",
                        outputFolder: restoredJob.outputFolder,
                        createdAt: restoredJob.createdAt,
                        attemptCount: item.attemptCount,
                        state: .failed,
                        lastErrorMessage: restoreMessage
                    )
                )
                continue
            }
            let queueState = mapLifecycleStateToQueueItemState(item.state)
            if queueState == .queued && item.state != .queued {
                restoredJob.lifecycleState = .queued
                try? jobStore?.updateState(jobID: restoredJob.id, state: .queued, lastError: nil)
            }
            queuedJobsByID[restoredJob.id] = restoredJob
            restoredItems.append(
                QueueItem(
                    id: restoredJob.id,
                    url: restoredJob.urls.first ?? "",
                    outputFolder: restoredJob.outputFolder,
                    createdAt: restoredJob.createdAt,
                    attemptCount: item.attemptCount,
                    state: queueState,
                    lastErrorMessage: item.lastError
                )
            )
        }
        queueItems = restoredItems
        isQueueRunning = queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling })
    }

    private func isLegacyRedactedPersistedJob(_ job: DownloadJob) -> Bool {
        let hasRedactedURL = job.urls.contains { $0 == "<redacted>" }
        let hasRedactedOutputFolder = job.outputFolder == "<redacted>"
        return hasRedactedURL || hasRedactedOutputFolder
    }

    private func mapLifecycleStateToQueueItemState(_ state: DownloadJobLifecycleState) -> QueueItemState {
        switch state {
        case .queued:
            return .queued
        case .fetchingInfo, .preparing, .downloading, .postprocessing:
            // Persisted in-flight jobs are retried from queued on launch.
            return .queued
        case .completed:
            return .success
        case .failed:
            return .failed
        case .canceled:
            return .canceled
        case .blocked:
            return .failed
        }
    }

    private func debugInfoPayload() -> String {
        let scan = currentToolScan(forceRefresh: true)
        let required = missingRequiredTools(from: scan)
        let optional = missingOptionalTools(from: scan)
        let telemetryCounters = (try? jobStore?.fetchTelemetryCounters()) ?? [:]
        let launchSnapshot = LaunchPerformanceTracker.shared.snapshot()
        let bundle = Bundle.main
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
        let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "unknown"
        let summary: [String] = [
            "App version: \(version) (\(build))",
            "Install state: \(String(describing: installState))",
            "Download state: \(runner.state.rawValue)",
            launchSnapshot.summary,
            "Required missing: \(required.joined(separator: ", "))",
            "Optional missing: \(optional.joined(separator: ", "))",
            "startAtLogin requested: \(settingsStore.model.startAtLogin)",
            "startAtLogin active: \(startupService.isEnabled)",
            "hidePersonalInformation: \(settingsStore.model.hidePersonalInformation)",
            "Queue size: \(queueItems.count)",
            "Engine channel: \(settingsStore.model.engineChannel.rawValue)",
            "Engine version: \(engineVersion)",
            "Engine update status: \(engineUpdateStatus)",
            "Telemetry counters: \(telemetryCounters)",
            "Last line: \(sanitizeSensitiveText(runner.lastLine))",
            "Local recommendation: \(localRecommendationSummary)"
        ]
        let diagnosticLines = installDiagnostics.suffix(40).map { entry in
            "\(entry.timestamp): [\(entry.level.rawValue)] \(sanitizeSensitiveText(entry.message))"
        }
        return (summary + ["", "Recent install diagnostics:"] + diagnosticLines).joined(separator: "\n")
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

    private func enqueue(urls: [String], tools: ToolPaths, autoStart: Bool) {
        var queuedAny = false
        for url in urls {
            let incomingKey = URLParser.duplicateKey(for: url)
            let alreadyQueued = queueItems.contains {
                URLParser.duplicateKey(for: $0.url) == incomingKey &&
                ($0.state == .queued || $0.state == .running || $0.state == .canceling)
            }
            if alreadyQueued {
                continue
            }
            if siteCapabilities.isPlaylistDetected && settingsStore.model.playlistMode == .single {
                settingsStore.model.playlistMode = .full
            }
            let job = JobFactory.makeJob(urls: [url], settings: settingsStore.model)
            do {
                try FileManager.default.createDirectory(atPath: job.outputFolder, withIntermediateDirectories: true)
            } catch {
                let message = "Failed to create output folder '\(job.outputFolder)': \(error.localizedDescription)"
                queueItems.append(
                    QueueItem(
                        id: job.id,
                        url: url,
                        outputFolder: job.outputFolder,
                        createdAt: Date(),
                        attemptCount: 0,
                        state: .failed,
                        lastErrorMessage: message
                    )
                )
                lastErrorMessage = message
                lastErrorCategory = .unknown
                continue
            }
            var mutableJob = job
            mutableJob.lifecycleState = .queued
            queuedJobsByID[mutableJob.id] = mutableJob
            queueItems.append(
                QueueItem(
                    id: mutableJob.id,
                    url: url,
                    outputFolder: mutableJob.outputFolder,
                    createdAt: Date(),
                    attemptCount: 0,
                    state: .queued,
                    lastErrorMessage: nil
                )
            )
            try? queueScheduler?.enqueue(mutableJob)
            queuedAny = true
        }
        if queuedAny {
            if autoStart {
                stopQueueAfterCurrent = false
                isQueuePaused = false
                settingsStore.model.pauseQueueAfterCurrent = false
                isQueueRunning = true
                startNextQueuedJobIfNeeded()
            } else {
                stopQueueAfterCurrent = true
                isQueuePaused = true
                settingsStore.model.pauseQueueAfterCurrent = true
                if activeQueueID == nil {
                    isQueueRunning = false
                }
            }
        }
    }

    private func bindRunnerState() {
        runner.$activityPhase
            .receive(on: RunLoop.main)
            .sink { [weak self] phase in
                guard let self else { return }
                self.persistLifecyclePhaseIfNeeded(phase)
            }
            .store(in: &cancellables)
    }

    private func bindSettingsState() {
        settingsStore.$model
            .map(\.engineChannel)
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] channel in
                guard let self else { return }
                self.pendingEngineRelease = nil
                self.pendingEngineChannel = nil
                self.engineVersion = AppViewModel.detectBundledEngineVersion(
                    channel: channel,
                    installCoordinator: self.engineInstallCoordinator
                )
                self.toolPaths = nil
                self.updateEngineUpdateConfiguration(for: channel)

                if self.automaticEngineChecksEnabled, self.settingsStore.model.engineUpdatePolicy == .autoCheckPromptApply {
                    self.triggerEngineUpdateCheck()
                }
            }
            .store(in: &cancellables)

        settingsStore.$model
            .map(\.playlistMode)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateLargePlaylistRequirement()
            }
            .store(in: &cancellables)
    }

    private func incrementTelemetryCounterIfEnabled(named name: String) {
        guard settingsStore.model.telemetryOptIn else { return }
        try? jobStore?.incrementTelemetryCounter(named: name)
    }

    private func persistLifecyclePhaseIfNeeded(_ phase: Runner.ActivityPhase) {
        guard phase == .postProcessing else { return }
        guard !hasPersistedPostProcessingForActiveJob else { return }
        guard let activeQueueID else { return }
        try? queueScheduler?.markPostProcessing(jobID: activeQueueID)
        hasPersistedPostProcessingForActiveJob = true
    }

    private func persistQueueMutation(action: String, _ mutation: () throws -> Void) {
        do {
            try mutation()
        } catch {
            let message = "Queue persistence failed (\(action)): \(error.localizedDescription)"
            lastErrorMessage = message
            lastErrorCategory = .disk
        }
    }

    private func startNextQueuedJobIfNeeded() {
        if stopQueueAfterCurrent {
            if !queueItems.contains(where: { $0.state == .queued }) {
                stopQueueAfterCurrent = false
                isQueuePaused = false
                settingsStore.model.pauseQueueAfterCurrent = false
            }
            isQueueRunning = false
            return
        }
        guard runner.state == .idle || runner.state == .success || runner.state == .error || runner.state == .canceled else {
            return
        }
        // Keep queue execution deterministic: only one queue item is active at a time.
        guard activeQueueID == nil else { return }
        guard let nextIndex = queueItems.firstIndex(where: { $0.state == .queued }) else {
            isQueueRunning = false
            isQueuePaused = false
            settingsStore.model.pauseQueueAfterCurrent = false
            return
        }
        guard ensureToolPathsForQueue() else { return }
        guard let tools = toolPaths else { return }

        queueItems[nextIndex].state = .running
        queueItems[nextIndex].attemptCount += 1
        queueItems[nextIndex].lastErrorMessage = nil
        let queueItemID = queueItems[nextIndex].id
        activeQueueID = queueItemID
        hasPersistedPostProcessingForActiveJob = false
        isQueueRunning = true

        guard let job = queuedJobsByID[queueItemID] else {
            queueItems[nextIndex].state = .failed
            queueItems[nextIndex].lastErrorMessage = "Job payload missing."
            activeQueueID = nil
            return
        }
        try? queueScheduler?.incrementAttempt(jobID: queueItemID)
        try? queueScheduler?.markFetchingInfo(jobID: queueItemID)
        try? queueScheduler?.markPreparing(jobID: queueItemID)
        try? queueScheduler?.markDownloading(jobID: queueItemID)

        currentJob = job
        recentJobs.append(job)
        refreshLocalRecommendation()
        let logURL = logFileURL(for: job)

        runner.run(job: job, tools: tools, logURL: logURL) { [weak self] result in
            guard let self else { return }
            DispatchQueue.main.async {
                self.completeQueueItem(id: queueItemID, result: result, job: job, logURL: logURL)
            }
        }
    }

    private func ensureToolPathsForQueue() -> Bool {
        if toolPaths != nil {
            return true
        }
        do {
            let tools = try toolLocator.locate()
            toolPaths = applyManagedEnginePreference(tools: tools)
            return true
        } catch {
            isQueueRunning = false
            lastErrorMessage = error.localizedDescription
            lastErrorCategory = .missingTool
            settingsStore.didCompleteOnboarding = false
            pendingInteractionEvent = .openOnboarding
            return false
        }
    }

    private func completeQueueItem(id: UUID, result: Result<Void, Error>, job: DownloadJob, logURL: URL) {
        defer {
            activeQueueID = nil
            hasPersistedPostProcessingForActiveJob = false
            startNextQueuedJobIfNeeded()
        }

        guard let index = queueItems.firstIndex(where: { $0.id == id }) else { return }

        switch result {
        case .success:
            queueItems[index].state = .success
            queueItems[index].lastErrorMessage = nil
            queuedJobsByID[id] = nil
            lastErrorMessage = nil
            lastErrorCategory = nil
            try? queueScheduler?.markCompleted(jobID: id)
            cleanupTemporaryArtifacts(for: id)
            if job.openFolderWhenDone {
                NSWorkspace.shared.open(URL(fileURLWithPath: job.outputFolder))
            }
            DownloadNotificationService.shared.notifySuccess(outputFolder: job.outputFolder, logPath: logURL.path)
        case .failure(let error):
            let isCanceled = (error as NSError).code == 2 ||
                error.localizedDescription.localizedCaseInsensitiveContains("canceled") ||
                queueItems[index].state == .canceling

            if isCanceled {
                queueItems[index].state = .canceled
                queueItems[index].lastErrorMessage = nil
                lastErrorMessage = nil
                lastErrorCategory = nil
                try? queueScheduler?.markCanceled(jobID: id)
                cleanupTemporaryArtifacts(for: id)
                break
            }

            queueItems[index].state = .failed
            queueItems[index].lastErrorMessage = error.localizedDescription
            lastErrorMessage = error.localizedDescription
            let category = categorizeError(error: error, lastLine: runner.lastLine)
            lastErrorCategory = category
            try? queueScheduler?.markFailed(jobID: id, message: error.localizedDescription)
            cleanupTemporaryArtifacts(for: id)
            DownloadNotificationService.shared.notifyFailure(message: error.localizedDescription, logPath: logURL.path)
        }
    }

    private func categorizeError(error: Error, lastLine: String) -> DownloadErrorCategory {
        let combined = "\(error.localizedDescription) \(lastLine)".lowercased()
        if combined.contains("missing tool") || combined.contains("not found") || combined.contains("no such file") {
            return .missingTool
        }
        if combined.contains("cookie") || combined.contains("sign in") || combined.contains("login") || combined.contains("403") {
            return .auth
        }
        if combined.contains("network") || combined.contains("timed out") || combined.contains("connection") || combined.contains("temporary failure") {
            return .network
        }
        if combined.contains("extractor") || combined.contains("unsupported url") || combined.contains("unable to extract") {
            return .extractor
        }
        if combined.contains("no space left") || combined.contains("disk full") || combined.contains("permission denied") {
            return .disk
        }
        if combined.contains("ffmpeg") || combined.contains("post-process") || combined.contains("postprocess") {
            return .postprocess
        }
        return .unknown
    }

    private func tempArtifactsRootURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("tmp", isDirectory: true)
    }

    private func cleanupTemporaryArtifactsOnLaunch() {
        let root = tempArtifactsRootURL()
        let retained = Set(queuedJobsByID.keys.map(\.uuidString))
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        for entry in entries where entry.hasDirectoryPath {
            if retained.contains(entry.lastPathComponent) {
                continue
            }
            try? FileManager.default.removeItem(at: entry)
        }
    }

    private func cleanupTemporaryArtifacts(for jobID: UUID) {
        let jobTempDirectory = tempArtifactsRootURL().appendingPathComponent(jobID.uuidString, isDirectory: true)
        try? FileManager.default.removeItem(at: jobTempDirectory)
    }

    func cleanupTemporaryArtifactsForTesting(jobID: UUID) {
        cleanupTemporaryArtifacts(for: jobID)
    }

    private func refreshLocalRecommendation() {
        localRecommendation = deriveLocalRecommendation(from: recentJobs.load())
    }

    private enum HabitDayType: String {
        case weekday
        case weekend

        var title: String {
            switch self {
            case .weekday:
                return "weekday"
            case .weekend:
                return "weekend"
            }
        }
    }

    private enum HabitTimeBucket: String {
        case morning
        case afternoon
        case evening
        case night

        var title: String {
            rawValue
        }
    }

    private func deriveLocalRecommendation(from jobs: [DownloadJob]) -> LocalRecommendation? {
        let now = nowProvider()
        let (sample, contextReason) = recommendationSample(from: jobs, now: now)
        guard sample.count >= 3 else { return nil }

        let mediaType = mostFrequent(sample.map(\.mediaType)) ?? .videoWithAudio
        let preset = recommendedPreset(from: sample)

        let folders = sample
            .map(\.outputFolder)
            .filter { !$0.isEmpty && $0 != "<redacted>" }
        let outputFolder = mostFrequent(folders) ?? settingsStore.model.outputFolder

        let mediaCount = sample.filter { $0.mediaType == mediaType }.count
        let folderCount = folders.filter { $0 == outputFolder }.count
        var reason = "\(contextReason) \(mediaCount) used \(mediaType == .audioOnly ? "audio-only" : "video+audio")."
        if folderCount > 0 {
            reason += " Most-used output folder appeared \(folderCount)x."
        }

        return LocalRecommendation(
            preset: preset,
            mediaType: mediaType,
            outputFolder: outputFolder,
            reason: reason,
            sampleSize: sample.count
        )
    }

    private func recommendationSample(from jobs: [DownloadJob], now: Date) -> ([DownloadJob], String) {
        let recent = Array(jobs.prefix(20))
        let day = dayType(for: now)
        let bucket = timeBucket(for: now)
        let contextual = recent.filter {
            dayType(for: $0.createdAt) == day &&
            timeBucket(for: $0.createdAt) == bucket
        }

        if contextual.count >= 3 {
            return (
                Array(contextual.prefix(12)),
                "Matched your \(day.title) \(bucket.title) habit (\(contextual.count) local jobs)."
            )
        }

        let fallback = Array(recent.prefix(12))
        return (fallback, "Based on \(fallback.count) recent local jobs.")
    }

    private func dayType(for date: Date) -> HabitDayType {
        Calendar.current.isDateInWeekend(date) ? .weekend : .weekday
    }

    private func timeBucket(for date: Date) -> HabitTimeBucket {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<12:
            return .morning
        case 12..<17:
            return .afternoon
        case 17..<22:
            return .evening
        default:
            return .night
        }
    }

    private func recommendedPreset(from jobs: [DownloadJob]) -> SmartPreset {
        var scores: [SmartPreset: Int] = [
            .fast: 0,
            .balanced: 0,
            .bestQuality: 0,
            .audioOnly: 0
        ]

        for job in jobs {
            if job.mediaType == .audioOnly {
                scores[.audioOnly, default: 0] += 4
                continue
            }

            scores[.balanced, default: 0] += 2

            if job.videoQuality == .best || job.videoQuality == .max1440 {
                scores[.bestQuality, default: 0] += 2
            }
            if job.concurrentDownloads >= 3 || job.fragments >= 20 {
                scores[.bestQuality, default: 0] += 1
            }

            if job.videoQuality == .max720 || job.videoQuality == .max480 || job.videoQuality == .max360 {
                scores[.fast, default: 0] += 2
            }
            if job.rateLimit != nil || job.fragments <= 8 {
                scores[.fast, default: 0] += 1
            }
        }

        let tieBreakOrder: [SmartPreset] = [.balanced, .fast, .bestQuality, .audioOnly]
        return tieBreakOrder.max(by: { lhs, rhs in
            let lhsScore = scores[lhs, default: 0]
            let rhsScore = scores[rhs, default: 0]
            if lhsScore == rhsScore {
                return tieBreakOrder.firstIndex(of: lhs)! > tieBreakOrder.firstIndex(of: rhs)!
            }
            return lhsScore < rhsScore
        }) ?? .balanced
    }

    private func mostFrequent<T: Hashable>(_ values: [T]) -> T? {
        guard !values.isEmpty else { return nil }
        var counts: [T: Int] = [:]
        for value in values {
            counts[value, default: 0] += 1
        }
        return values.max { lhs, rhs in
            counts[lhs, default: 0] < counts[rhs, default: 0]
        }
    }

    private static func defaultAlertPresenter(title: String, message: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private static func makeDefaultJobStore() -> DefaultJobStoreResolution {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dbURL = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("jobs.sqlite")
        do {
            return DefaultJobStoreResolution(
                store: try DownloadJobStore(databaseURL: dbURL),
                errorMessage: nil
            )
        } catch {
            return DefaultJobStoreResolution(
                store: nil,
                errorMessage: "Queue storage unavailable. \(error.localizedDescription)"
            )
        }
    }

    private static func makeEngineUpdateService(installCoordinator: EngineInstallCoordinator) -> EngineUpdateService? {
        guard let verifier = loadPreferredEngineManifestVerifier() else {
            return nil
        }
        return EngineUpdateService(
            fileManager: .default,
            urlSession: .shared,
            manifestVerifier: verifier,
            manifestVerifierRefresher: { Self.loadPreferredEngineManifestVerifier() },
            installCoordinator: installCoordinator,
            nowProvider: Date.init
        )
    }

    private static func loadPreferredEngineManifestVerifier(fileManager: FileManager = .default) -> EngineManifestVerifier? {
        let candidates = engineManifestCandidateURLs(fileManager: fileManager)
        var selected: EngineManifestVerifier?
        for url in candidates {
            guard
                let manifestData = try? Data(contentsOf: url),
                let verifier = try? EngineManifestVerifier(manifestData: manifestData)
            else {
                continue
            }
            selected = choosePreferredManifestVerifier(current: selected, candidate: verifier)
        }
        return selected
    }

    private static func engineManifestCandidateURLs(fileManager: FileManager = .default) -> [URL] {
        var candidates: [URL] = []
        if let bundledURL = Bundle.main.url(forResource: "engine-manifest", withExtension: "json") {
            candidates.append(bundledURL)
        }
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let cachedURL = appSupport
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("engine-manifest.json")
            if fileManager.fileExists(atPath: cachedURL.path) {
                candidates.append(cachedURL)
            }
        }
        return candidates
    }

    private static func choosePreferredManifestVerifier(
        current: EngineManifestVerifier?,
        candidate: EngineManifestVerifier
    ) -> EngineManifestVerifier {
        guard let current else { return candidate }
        switch (current.generatedAtDate, candidate.generatedAtDate) {
        case let (existing?, incoming?):
            return incoming >= existing ? candidate : current
        case (nil, .some(_)):
            return candidate
        case (.some(_), nil):
            return current
        case (nil, nil):
            return current
        }
    }

    private static func detectBundledEngineVersion(
        channel: EngineChannel,
        installCoordinator: EngineInstallCoordinator
    ) -> String {
        let binaryURL = installCoordinator.activeBinaryURL(for: channel)
        guard FileManager.default.isExecutableFile(atPath: binaryURL.path) else {
            return "system"
        }
        // Avoid synchronous process probing on the main actor.
        return "managed"
    }

    static func sanitizeSensitiveTextForSupport(_ input: String) -> String {
        var sanitized = input
        let patterns: [(String, String)] = [
            (#"https?://\S+"#, "<redacted-url>"),
            (#"/Users/[^\s]+"#, "/Users/<redacted>"),
            (#"(?i)\bauthorization\s*:\s*bearer\s+\S+"#, "Authorization: <redacted>"),
            (#"(?i)\bbearer\s+\S+"#, "Bearer <redacted>"),
            (#"(?i)(cookies?(?:file)?|password|token)\s*[:=]\s*\S+"#, "$1=<redacted>")
        ]

        for (pattern, replacement) in patterns {
            sanitized = sanitized.replacingOccurrences(
                of: pattern,
                with: replacement,
                options: .regularExpression
            )
        }

        return sanitized
    }

    private func sanitizeSensitiveText(_ input: String) -> String {
        Self.sanitizeSensitiveTextForSupport(input)
    }

    private func updateEngineUpdateConfiguration(for channel: EngineChannel, resetStatus: Bool = true) {
        guard engineUpdateService != nil else {
            engineUpdateConfigured = false
            engineUpdateStatus = "Engine updater unavailable"
            return
        }
        if usesDefaultEngineUpdater {
            if let verifier = Self.loadPreferredEngineManifestVerifier(),
               verifier.hasConfiguredVersions(for: channel) {
                engineUpdateConfigured = true
                if resetStatus {
                    engineUpdateStatus = "Not checked"
                }
            } else {
                engineUpdateConfigured = false
                engineUpdateStatus = "Engine updates are not configured for \(channel.rawValue) in this build."
            }
            return
        }
        engineUpdateConfigured = true
        if resetStatus {
            engineUpdateStatus = "Not checked"
        }
    }

#if DEBUG
    var toolPathsForTesting: ToolPaths? {
        toolPaths
    }
#endif
}

extension AppViewModel {
    enum InstallMode {
        case missingOnly
        /// Opens Terminal prefilled with the install command.
        case prefilledTerminal
    }

    enum InstallState: Equatable {
        case idle
        case running
        case partial([String])
        case failed(String)
    }

    static func installCompletionState(missingRequiredTools: [String]) -> InstallState {
        missingRequiredTools.isEmpty ? .idle : .partial(missingRequiredTools)
    }

    private struct DependencyInstallPlan {
        var brewPackages: [String]
        var installYtDlpEjs: Bool

        var hasWork: Bool {
            !brewPackages.isEmpty || installYtDlpEjs
        }
    }

    private struct DependencyUpdatePlan {
        var brewPackages: [String]
        var manageYtDlpEjs: Bool

        var hasWork: Bool {
            !brewPackages.isEmpty || manageYtDlpEjs
        }
    }

    func installDependencies(mode: InstallMode) {
        if installState == .running { return }

        invalidateToolScanCache()
        let installPlan = dependencyInstallPlan()

        guard installPlan.hasWork else {
            let alert = NSAlert()
            alert.messageText = "All dependencies are already installed"
            alert.informativeText = "Nothing to install."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        var brewExecutablePath: String?
        if !installPlan.brewPackages.isEmpty {
            guard let brew = toolLocator.locateBrew() else {
                installState = .failed("Homebrew not found")
                appendInstallDiagnostic(level: .error, message: "Homebrew not found", suggestedAction: "Install Homebrew from brew.sh.")
                let alert = NSAlert()
                alert.messageText = "Homebrew not found"
                alert.informativeText = "Install Homebrew first from brew.sh, then retry installing dependencies."
                alert.addButton(withTitle: "Open brew.sh")
                alert.addButton(withTitle: "Cancel")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "https://brew.sh")!)
                }
                return
            }
            brewExecutablePath = brew.path
        }

        let command = dependencyInstallCommand(plan: installPlan, brewExecutablePath: brewExecutablePath)

        switch mode {
        case .prefilledTerminal:
            openTerminalPrefilled(command: command)
        case .missingOnly:
            runDependencyCommand(command, actionName: "Install")
        }
    }

    func updateDependencies(mode: InstallMode) {
        if installState == .running { return }

        invalidateToolScanCache()
        let updatePlan = dependencyUpdatePlan()

        guard updatePlan.hasWork else {
            let alert = NSAlert()
            alert.messageText = "No managed dependencies available for update"
            alert.informativeText = "Install dependencies first, then run update."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        var brewExecutablePath: String?
        if !updatePlan.brewPackages.isEmpty {
            guard let brew = toolLocator.locateBrew() else {
                installState = .failed("Homebrew not found")
                appendInstallDiagnostic(level: .error, message: "Homebrew not found", suggestedAction: "Install Homebrew from brew.sh.")
                let alert = NSAlert()
                alert.messageText = "Homebrew not found"
                alert.informativeText = "Install Homebrew first from brew.sh, then retry updating dependencies."
                alert.addButton(withTitle: "Open brew.sh")
                alert.addButton(withTitle: "Cancel")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "https://brew.sh")!)
                }
                return
            }
            brewExecutablePath = brew.path
        }

        let command = dependencyUpdateCommand(plan: updatePlan, brewExecutablePath: brewExecutablePath)

        switch mode {
        case .prefilledTerminal:
            openTerminalPrefilled(command: command)
        case .missingOnly:
            runDependencyCommand(command, actionName: "Dependency update")
        }
    }

    func installCommandPreview() -> String {
        let plan = dependencyInstallPlan()
        guard plan.hasWork else { return "All dependencies are installed" }
        let brewPath = toolLocator.locateBrew()?.path
        return dependencyInstallCommand(plan: plan, brewExecutablePath: brewPath)
    }

    func updateCommandPreview() -> String {
        let plan = dependencyUpdatePlan()
        guard plan.hasWork else { return "No managed dependencies available for update" }
        let brewPath = toolLocator.locateBrew()?.path
        return dependencyUpdateCommand(plan: plan, brewExecutablePath: brewPath)
    }

    private func dependencyInstallPlan() -> DependencyInstallPlan {
        var brewPackages = missingInstallableTools()
        let dependencyScan = toolLocator.scanYtDlpRecommendedDependencies()

        let needsYtDlpEjs = dependencyScan.ytDlpEjs == nil
        let hasJavaScriptRuntime = dependencyScan.javaScriptRuntime != nil
        let needsNodeForDependencies = needsYtDlpEjs || !hasJavaScriptRuntime
        if needsNodeForDependencies && dependencyScan.node == nil && !brewPackages.contains("node") {
            brewPackages.append("node")
        }

        return DependencyInstallPlan(
            brewPackages: brewPackages,
            installYtDlpEjs: needsYtDlpEjs
        )
    }

    private func dependencyUpdatePlan() -> DependencyUpdatePlan {
        let dependencyScan = toolLocator.scanYtDlpRecommendedDependencies()

        let needsYtDlpEjs = dependencyScan.ytDlpEjs == nil
        let hasJavaScriptRuntime = dependencyScan.javaScriptRuntime != nil
        let needsNodeForDependencies = needsYtDlpEjs || !hasJavaScriptRuntime

        var brewPackages: [String] = ["yt-dlp", "ffmpeg", "aria2"]
        if dependencyScan.node != nil || dependencyScan.ytDlpEjs != nil || needsNodeForDependencies {
            brewPackages.append("node")
        }

        return DependencyUpdatePlan(
            brewPackages: Array(Set(brewPackages)).sorted(),
            manageYtDlpEjs: true
        )
    }

    private func dependencyInstallCommand(plan: DependencyInstallPlan, brewExecutablePath: String?) -> String {
        var commands: [String] = []
        if !plan.brewPackages.isEmpty {
            let brewCommand = brewExecutablePath ?? "brew"
            commands.append("\(brewCommand) install " + plan.brewPackages.joined(separator: " "))
        }
        if plan.installYtDlpEjs {
            if let npmPath = toolLocator.locateNpm()?.path {
                commands.append("\(npmPath) install -g yt-dlp-ejs")
            } else {
                commands.append("/opt/homebrew/bin/npm install -g yt-dlp-ejs || /usr/local/bin/npm install -g yt-dlp-ejs || npm install -g yt-dlp-ejs")
            }
        }
        return commands.joined(separator: " && ")
    }

    private func dependencyUpdateCommand(plan: DependencyUpdatePlan, brewExecutablePath: String?) -> String {
        var commands: [String] = []
        let brewCommand = brewExecutablePath ?? "brew"

        if !plan.brewPackages.isEmpty {
            commands.append("\(brewCommand) update")
            let packageList = plan.brewPackages.joined(separator: " ")
            commands.append("\(brewCommand) install \(packageList)")
            commands.append("\(brewCommand) upgrade \(packageList)")
        }

        if plan.manageYtDlpEjs {
            if let npmPath = toolLocator.locateNpm()?.path {
                commands.append("\(npmPath) update -g yt-dlp-ejs || \(npmPath) install -g yt-dlp-ejs")
            } else {
                commands.append("/opt/homebrew/bin/npm update -g yt-dlp-ejs || /opt/homebrew/bin/npm install -g yt-dlp-ejs || /usr/local/bin/npm update -g yt-dlp-ejs || /usr/local/bin/npm install -g yt-dlp-ejs || npm update -g yt-dlp-ejs || npm install -g yt-dlp-ejs")
            }
        }

        return commands.joined(separator: " && ")
    }

    private func runDependencyCommand(_ command: String, actionName: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", command]
        let pipe = Pipe()
        let readHandle = pipe.fileHandleForReading
        process.standardOutput = pipe
        process.standardError = pipe

        installState = .running
        installLastLine = ""
        installDiagnostics = []
        installProcess = process
        let logURL = installLogURL()
        let diagnosticsService = InstallDiagnosticsService(logURL: logURL)
        installDiagnosticsService = diagnosticsService
        let header = "===== \(ISO8601DateFormatter().string(from: Date())) ====="
        diagnosticsService.startSession(header: header)
        appendInstallDiagnostic(level: .info, message: "Running \(actionName.lowercased()): \(command)", suggestedAction: nil)

        readHandle.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else { return }
            diagnosticsService.append(data: data)
            if let output = String(data: data, encoding: .utf8) {
                DispatchQueue.main.async {
                    let lines = output.split(separator: "\n")
                    if let last = lines.last {
                        let message = String(last)
                        self?.installLastLine = message
                        self?.appendInstallDiagnostic(level: self?.diagnosticLevel(for: message) ?? .info, message: message, suggestedAction: nil)
                    }
                }
            }
        }

        do {
            try process.run()
        } catch {
            readHandle.readabilityHandler = nil
            installState = .failed(error.localizedDescription)
            appendInstallDiagnostic(level: .error, message: error.localizedDescription, suggestedAction: "View install log for details.")
            installProcess = nil
            installDiagnosticsService?.finishSession()
            installDiagnosticsService = nil
            return
        }

        process.terminationHandler = { [weak self] proc in
            readHandle.readabilityHandler = nil
            let remaining = readHandle.readDataToEndOfFile()
            if !remaining.isEmpty {
                diagnosticsService.append(data: remaining)
            }
            diagnosticsService.finishSession()
            DispatchQueue.main.async {
                guard let self else { return }
                if proc.terminationStatus == 0 {
                    self.invalidateToolScanCache()
                    let scan = self.currentToolScan(forceRefresh: true)
                    let missingRequired = self.missingRequiredTools(from: scan)
                    let missingOptional = self.missingOptionalTools(from: scan)
                    let recommendedMissing = self.missingYtDlpDependencies()
                    self.installState = AppViewModel.installCompletionState(missingRequiredTools: missingRequired)
                    if missingRequired.isEmpty && missingOptional.isEmpty && recommendedMissing.isEmpty {
                        self.appendInstallDiagnostic(level: .info, message: "\(actionName) finished successfully.", suggestedAction: nil)
                    } else if missingRequired.isEmpty && missingOptional.isEmpty {
                        self.appendInstallDiagnostic(
                            level: .warning,
                            message: "\(actionName) finished. Remaining yt-dlp dependencies: \(recommendedMissing.joined(separator: ", "))",
                            suggestedAction: "Re-run install or install the remaining dependencies manually."
                        )
                    } else if missingRequired.isEmpty {
                        self.appendInstallDiagnostic(level: .warning, message: "\(actionName) finished. Additional tools still missing: \(missingOptional.joined(separator: ", "))", suggestedAction: "Install remaining tools for full feature coverage.")
                    } else {
                        self.appendInstallDiagnostic(level: .warning, message: "\(actionName) finished but missing required tools: \(missingRequired.joined(separator: ", "))", suggestedAction: "Retry install missing tools.")
                    }
                } else {
                    self.installState = .failed("\(actionName.lowercased()) exited with \(proc.terminationStatus)")
                    self.appendInstallDiagnostic(level: .error, message: "\(actionName.lowercased()) exited with \(proc.terminationStatus)", suggestedAction: "Open install log and retry.")
                }
                self.installProcess = nil
                self.installDiagnosticsService = nil
            }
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

    func panelVisibility(showAdvanced: Bool, showAuthAdvanced: Bool, forcePlaylistUI: Bool) -> PanelVisibility {
        let scan = currentToolScan()
        return PanelVisibility(
            input: PanelVisibilityInput(
                mode: settingsStore.model.appMode,
                capabilities: siteCapabilities,
                showAdvanced: showAdvanced,
                showAuthAdvanced: showAuthAdvanced,
                forcePlaylistUI: forcePlaylistUI,
                hasAria2c: scan.aria2c != nil
            )
        )
    }

    private func missingInstallableTools() -> [String] {
        let scan = currentToolScan()
        return missingRequiredTools(from: scan) + missingOptionalTools(from: scan)
    }

    private func missingYtDlpDependencies() -> [String] {
        let scan = toolLocator.scanYtDlpRecommendedDependencies()
        var missing: [String] = []
        if scan.ytDlpEjs == nil {
            missing.append("yt-dlp-ejs")
        }
        if scan.javaScriptRuntime == nil {
            missing.append("javascript runtime (deno/node/bun/quickjs)")
        }
        return missing
    }

    func refreshInstallerToolScan() {
        invalidateToolScanCache()
    }

    private func missingRequiredTools() -> [String] {
        missingRequiredTools(from: currentToolScan())
    }

    private func missingOptionalTools() -> [String] {
        missingOptionalTools(from: currentToolScan())
    }

    private func currentToolScan(forceRefresh: Bool = false) -> ToolScan {
        if !forceRefresh,
           let cachedToolScan,
           Date().timeIntervalSince(cachedToolScan.timestamp) < Self.toolScanCacheTTL {
            return cachedToolScan.scan
        }

        let scan = toolLocator.scan()
        cachedToolScan = (timestamp: Date(), scan: scan)
        return scan
    }

    private func invalidateToolScanCache() {
        cachedToolScan = nil
    }

    private func missingRequiredTools(from scan: (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)) -> [String] {
        ToolPolicy.requiredTools.compactMap { tool in
            switch tool {
            case .ytDlp:
                return scan.ytDlp == nil ? tool.rawValue : nil
            case .ffmpeg:
                return scan.ffmpeg == nil ? tool.rawValue : nil
            case .aria2c:
                return scan.aria2c == nil ? tool.rawValue : nil
            }
        }
    }

    private func missingOptionalTools(from scan: (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)) -> [String] {
        ToolPolicy.optionalTools.compactMap { tool in
            switch tool {
            case .ytDlp:
                return scan.ytDlp == nil ? tool.rawValue : nil
            case .ffmpeg:
                return scan.ffmpeg == nil ? tool.rawValue : nil
            case .aria2c:
                return scan.aria2c == nil ? tool.rawValue : nil
            }
        }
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
