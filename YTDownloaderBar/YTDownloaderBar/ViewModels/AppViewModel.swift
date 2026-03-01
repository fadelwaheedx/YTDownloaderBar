import AppKit
import Foundation
import Combine
import UniformTypeIdentifiers

@MainActor
final class AppViewModel: ObservableObject {
    enum DownloadStartSource {
        case userInput
        case clipboardMonitor
        case historyRerun
        case appIntent
    }

    private static let supportLogRedactor = LogRedactor()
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
    @Published private(set) var updateAllStatus: String = "Ready"
    @Published private(set) var updateAllInFlight: Bool = false
    @Published private(set) var updateAllLastSummary: String = ""
    @Published private(set) var siteCapabilities: SiteCapabilitySnapshot = .unknown
    @Published private(set) var preflightInProgress: Bool = false
    @Published private(set) var largePlaylistConfirmationRequired: Bool = false
    @Published private(set) var strictOverrideStatusMessage: String?
    @Published private(set) var historyEntries: [DownloadHistoryEntry] = []
    @Published private(set) var hasMoreHistory: Bool = true
    private var historyPage: Int = 0
    private let historyPageSize: Int = 50
    @Published private(set) var safetyAuditEvents: [SafetyAuditEvent] = []
    @Published private(set) var showingCompletionDialog = false
    @Published private(set) var completionDialogFileName: String = ""
    @Published private(set) var completionDialogFileSize: String = ""
    @Published private(set) var completionDialogFilePath: String?
    @Published private(set) var formatInspectorOptions: [FormatInspectorOption] = []
    @Published private(set) var formatInspectorStatus: String = "Idle"
    @Published private(set) var formatInspectorInProgress = false
    @Published private(set) var siteProfiles: [SiteProfile] = []
    @Published private(set) var queueTemplates: [QueueTemplate] = []
    @Published private(set) var queueSchedulePolicy: QueueSchedulePolicy = .default
    @Published private(set) var liveRunLogTail: [String] = []
    @Published private(set) var liveRunLogPath: String?
    @Published private(set) var queueSchedulingStatusMessage: String?
    @Published private(set) var safetyPolicyBundleStatusMessage: String?

    static let openOnboardingNotification = Notification.Name("OpenOnboarding")

    var settingsStore: SettingsStore
    let runner: Runner
    let recentJobs: RecentJobsStore
    let toolLocator: ToolLocator
    let startupService: StartupService
    let shortcutService: ShortcutService
    let appUpdateService: AppUpdateService
    private let engineUpdateService: EngineUpdating?
    private let managedDependencyService: ManagedDependencyServicing
    private let dependencyUpdateService: DependencyUpdating
    private let dependencyRuntimeManager = DependencyRuntimeManager()
    private let engineInstallCoordinator = EngineInstallCoordinator()
    private let alertPresenter: @MainActor (String, String) -> Void
    private let nowProvider: () -> Date
    private let automaticEngineChecksEnabled: Bool
    private let usesDefaultEngineUpdater: Bool
    private let preflightService: SitePreflighting
    private let safetyPolicyEngine: SafetyPolicyEngine
    private let pinService: PINService
    private let safetyAuditStore: SafetyAuditStore?
    private let historyStore: DownloadHistoryStore
    private let historyURLOpener: (URL) -> Void
    private let historyClipboardWriter: (String) -> Void
    private let downloadsFolderOpener: (URL) -> Void
    private let externalURLOpener: (URL) -> Void
    private let supportBundleBuilder: SupportBundleBuilder
    private let logRedactor: LogRedactor
    private let formatInspectorService: FormatInspecting
    private let siteProfileStore: SiteProfileStore
    private let queuePlanningStore: QueuePlanningStore
    private let safetyPolicyBundleService: SafetyPolicyBundling
    private let siteHealthHintService: SiteHealthHinting
    private let ejsPolicyValidator: EJSTrustPolicyValidating

    private var redactPersonalInfo = false

    private var toolPaths: ToolPaths?
    private var installDiagnosticsService: InstallDiagnosticsService?
    private var deferredDependencyAction: DeferredDependencyAction?
    private var deferredEngineUpdateAction: DeferredEngineUpdateAction?
    private var deferredUpdateAllAction = false
    private var queuedJobsByID: [UUID: DownloadJob] = [:]
    private let jobStore: DownloadJobStore?
    private var queueScheduler: QueueScheduler?
    private var pendingEngineRelease: EngineReleaseDescriptor?
    private var pendingEngineChannel: EngineChannel?
    private var activeQueueID: UUID?
    private var preflightTasksByURL: [String: Task<Void, Never>] = [:]
    private var preflightSnapshotsByURL: [String: SiteCapabilitySnapshot] = [:]
    private var primaryPreflightURLToken: String?
    private var trackedPreflightURLs: Set<String> = []
    private var hasConfirmedLargePlaylistStart = false
    private var safetyBlockReasonsByURL: [String: String] = [:]
    private var stopQueueAfterCurrent = false
    private var cancellables = Set<AnyCancellable>()
    private var hasPersistedPostProcessingForActiveJob = false
    private let jobSnapshotStore = DownloadJobSnapshotStore()
    private var persistedJobRecords: [UUID: DownloadJobPersistenceRecord] = [:]
    private var runSnapshotsByJobID: [UUID: DownloadJobRunSnapshot] = [:]
    private var removedQueueIDs: Set<UUID> = []
    private var pendingRemovalQueueIDs: Set<UUID> = []
    private var commandSummaryByJobID: [UUID: String] = [:]
    private var finalFilePathByJobID: [UUID: String] = [:]
    private var snapshotTimer: Timer?
    private var snapshotPersistTask: Task<Void, Never>?
    private var cachedToolScan: (timestamp: Date, scan: ToolScan)?
    private static let toolScanCacheTTL: TimeInterval = 2
    #if DEBUG
    typealias ToolScan = (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)
    #else
    private typealias ToolScan = (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)
    #endif

    private struct DefaultJobStoreResolution {
        let store: DownloadJobStore?
        let errorMessage: String?
    }

    private struct SafetyConfigSnapshot: Equatable {
        let mode: SafetyMode
        let policy: SafetyPolicySettings
    }

    private struct UpdateAllRunSession {
        let startedAt: Date
        let appSummary: String
    }

    private enum DeferredDependencyAction {
        case installMissing
        case updateAll
    }

    private enum DeferredEngineUpdateAction {
        case check
        case apply
    }

    private var updateAllRunSession: UpdateAllRunSession?

    init(
        settingsStore: SettingsStore = SettingsStore(),
        runner: Runner = Runner(),
        recentJobs: RecentJobsStore = RecentJobsStore(),
        toolLocator: ToolLocator = ToolLocator(),
        startupService: StartupService = StartupService(),
        shortcutService: ShortcutService = ShortcutService(),
        appUpdateService: AppUpdateService? = nil,
        engineUpdateService: EngineUpdating? = nil,
        managedDependencyService: ManagedDependencyServicing = ManagedDependencyService(),
        dependencyUpdateService: DependencyUpdating? = nil,
        preflightService: SitePreflighting = SitePreflightService(),
        safetyPolicyEngine: SafetyPolicyEngine = SafetyPolicyEngine(),
        formatInspectorService: FormatInspecting = FormatInspectorService(),
        siteProfileStore: SiteProfileStore = SiteProfileStore(),
        queuePlanningStore: QueuePlanningStore = QueuePlanningStore(),
        safetyPolicyBundleService: SafetyPolicyBundling = SafetyPolicyBundleService(),
        siteHealthHintService: SiteHealthHinting = SiteHealthHintService(),
        ejsPolicyValidator: EJSTrustPolicyValidating = EJSComponentPolicy(),
        pinService: PINService? = nil,
        safetyAuditStore: SafetyAuditStore? = nil,
        historyStore: DownloadHistoryStore = DownloadHistoryStore(),
        historyURLOpener: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        historyClipboardWriter: @escaping (String) -> Void = {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString($0, forType: .string)
        },
        downloadsFolderOpener: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        externalURLOpener: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        supportBundleBuilder: SupportBundleBuilder = SupportBundleBuilder(),
        logRedactor: LogRedactor = LogRedactor(),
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
        self.managedDependencyService = managedDependencyService
        self.dependencyUpdateService = dependencyUpdateService ?? DependencyUpdateService(managedDependencyService: managedDependencyService)
        self.preflightService = preflightService
        self.safetyPolicyEngine = safetyPolicyEngine
        self.formatInspectorService = formatInspectorService
        self.siteProfileStore = siteProfileStore
        self.queuePlanningStore = queuePlanningStore
        self.safetyPolicyBundleService = safetyPolicyBundleService
        self.siteHealthHintService = siteHealthHintService
        self.ejsPolicyValidator = ejsPolicyValidator
        self.pinService = pinService ?? PINService(defaults: settingsStore.backingDefaults)
        self.safetyAuditStore = safetyAuditStore ?? SafetyAuditStore()
        self.historyStore = historyStore
        self.historyURLOpener = historyURLOpener
        self.historyClipboardWriter = historyClipboardWriter
        self.downloadsFolderOpener = downloadsFolderOpener
        self.externalURLOpener = externalURLOpener
        self.supportBundleBuilder = supportBundleBuilder
        self.logRedactor = logRedactor
        if self.settingsStore.model.safetyMode == .off {
            self.settingsStore.model.safetyMode = .balanced
        }
        self.settingsStore.model.startAtLogin = startupService.isEnabled
        normalizeTransferSettingsIfNeeded()
        self.appUpdateReady = resolvedAppUpdateService.canCheckForUpdates
        self.appUpdateStatus = resolvedAppUpdateService.availabilityDescription
        self.engineVersion = AppViewModel.detectBundledEngineVersion(
            channel: settingsStore.model.engineChannel,
            installCoordinator: engineInstallCoordinator
        )
        updateEngineUpdateConfiguration(for: settingsStore.model.engineChannel)
        self.stopQueueAfterCurrent = settingsStore.model.pauseQueueAfterCurrent
        self.isQueuePaused = settingsStore.model.pauseQueueAfterCurrent
        let processArguments = ProcessInfo.processInfo.arguments
        if processArguments.contains("--uitest-reset-queue") {
            resetQueuePersistenceForUITest()
        }
        restorePersistedQueue()
        restorePersistedSnapshots()
        cleanupTemporaryArtifactsOnLaunch()
        refreshHistory()
        refreshSafetyAuditEvents()
        refreshSiteProfiles()
        refreshQueuePlanning()
        bindRunnerState()
        bindRunnerEventStream()
        bindSettingsState()
        ABTestingService.shared.setFlags(settingsStore.model.activeExperiments)
        refreshLocalRecommendation()
        if processArguments.contains("--uitest-reset-history") {
            if !historyStore.clear() {
                self.lastErrorMessage = "History persistence failed (clear)."
                self.lastErrorCategory = .disk
            }
        }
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

    private func resetQueuePersistenceForUITest() {
        snapshotPersistTask?.cancel()
        snapshotPersistTask = nil
        queueItems.removeAll()
        queuedJobsByID.removeAll()
        persistedJobRecords.removeAll()
        runSnapshotsByJobID.removeAll()
        removedQueueIDs.removeAll()
        pendingRemovalQueueIDs.removeAll()
        commandSummaryByJobID.removeAll()
        finalFilePathByJobID.removeAll()
        activeQueueID = nil
        hasPersistedPostProcessingForActiveJob = false
        snapshotTimer?.invalidate()
        snapshotTimer = nil
        do {
            try queueScheduler?.clearAll()
        } catch {
            lastErrorMessage = "Queue persistence failed (uitest-reset-queue): \(error.localizedDescription)"
            lastErrorCategory = .disk
        }
        do {
            try jobSnapshotStore.clear()
        } catch {
            lastErrorMessage = "Job snapshot reset failed (uitest-reset-queue): \(error.localizedDescription)"
            lastErrorCategory = .disk
        }
    }

    deinit {
        preflightTasksByURL.values.forEach { $0.cancel() }
        snapshotTimer?.invalidate()
        snapshotPersistTask?.cancel()
        runner.eventObserver = nil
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
        case .paused:
            phase = .paused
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
        case .paused:
            phaseText = "Paused"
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
            isCancelable: runner.state == .running || runner.state == .paused,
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

        let blockedCount = latestInputAnalysis.blockedLinks.count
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
        if settingsStore.model.safetyMode != .strictAllowlistOnly {
            strictOverrideStatusMessage = "Strict override is only available when Safety mode is set to Strict."
            return
        }
        if !pinService.isConfigured {
            strictOverrideStatusMessage = "Set a Strict PIN before requesting an override."
            return
        }
        strictOverrideStatusMessage = "Enter your Strict PIN to enable a temporary override."
    }

    var isStrictPINConfigured: Bool {
        pinService.isConfigured
    }

    var isStrictOverrideActive: Bool {
        strictOverrideInEffect
    }

    @discardableResult
    func configureStrictPIN(_ pin: String) -> Bool {
        let configured = pinService.setPIN(pin)
        if configured {
            strictOverrideStatusMessage = "Strict PIN configured."
        } else {
            strictOverrideStatusMessage = "PIN must be at least 4 digits."
        }
        return configured
    }

    func requestStrictOverride(pin: String) {
        guard settingsStore.model.safetyMode == .strictAllowlistOnly else {
            strictOverrideStatusMessage = "Strict override is only available when Safety mode is set to Strict."
            return
        }

        switch pinService.verify(pin: pin) {
        case .success:
            if let remaining = pinService.overrideRemaining() {
                strictOverrideStatusMessage = "Strict override active for \(formatDuration(remaining))."
            } else {
                strictOverrideStatusMessage = "Strict override active."
            }
        case .invalid(let remainingAttempts):
            strictOverrideStatusMessage = "Invalid PIN. \(remainingAttempts) attempts remaining."
        case .locked(let remainingSeconds):
            strictOverrideStatusMessage = "PIN locked. Try again in \(formatDuration(remainingSeconds))."
        case .notConfigured:
            strictOverrideStatusMessage = "Set a Strict PIN before requesting an override."
        }
    }

    func addBlockedURLDomainToAllowlist(_ url: String) {
        _ = url
        strictOverrideStatusMessage = "Allowlist actions are not available in the UI. Edit policy through managed configuration."
    }

    func safetyReason(for url: String) -> String {
        safetyBlockReasonsByURL[url] ?? "Blocked by current safety policy."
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
        applySafetyPolicyPreview(to: URLParser.analyze(raw: raw))
    }

    func syncInputAnalysis(raw: String) {
        let rawAnalysis = URLParser.analyze(raw: raw)
        if rawAnalysis.readyLinks.first != primaryPreflightURLToken {
            hasConfirmedLargePlaylistStart = false
        }
        triggerPreflightIfNeeded(for: rawAnalysis)
        latestInputAnalysis = applySafetyPolicyPreview(to: rawAnalysis)
        updateLargePlaylistRequirement()
    }

    private func triggerPreflightIfNeeded(for analysis: URLInputAnalysis) {
        let readyLinks = analysis.readyLinks
        guard let firstURL = readyLinks.first else {
            preflightTasksByURL.values.forEach { $0.cancel() }
            preflightTasksByURL.removeAll()
            preflightSnapshotsByURL.removeAll()
            trackedPreflightURLs.removeAll()
            primaryPreflightURLToken = nil
            preflightInProgress = false
            siteCapabilities = .unknown
            largePlaylistConfirmationRequired = false
            return
        }
        let readySet = Set(readyLinks)
        trackedPreflightURLs = readySet
        primaryPreflightURLToken = firstURL

        for (url, task) in preflightTasksByURL where !readySet.contains(url) {
            task.cancel()
            preflightTasksByURL[url] = nil
        }
        preflightSnapshotsByURL.keys
            .filter { !readySet.contains($0) }
            .forEach { preflightSnapshotsByURL.removeValue(forKey: $0) }

        if let snapshot = preflightSnapshot(for: firstURL) {
            siteCapabilities = snapshot
            if snapshot.isPlaylistDetected, settingsStore.model.playlistMode == .single {
                settingsStore.model.playlistMode = .full
            }
        } else {
            siteCapabilities = .unknown
        }

        let scanned = toolLocator.scan()
        let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        let ytDlpURL = FileManager.default.isExecutableFile(atPath: managedURL.path) ? managedURL : scanned.ytDlp
        for url in readyLinks where preflightSnapshot(for: url) == nil && preflightTasksByURL[url] == nil {
            preflightTasksByURL[url] = Task { [weak self] in
                guard let self else { return }
                let snapshot = await preflightService.probe(url: url, ytDlpURL: ytDlpURL)
                await MainActor.run {
                    self.preflightTasksByURL[url] = nil
                    guard self.trackedPreflightURLs.contains(url) else {
                        self.preflightInProgress = !self.preflightTasksByURL.isEmpty
                        return
                    }
                    self.preflightSnapshotsByURL[url] = snapshot
                    if url == self.primaryPreflightURLToken {
                        self.siteCapabilities = snapshot
                        if snapshot.isPlaylistDetected, self.settingsStore.model.playlistMode == .single {
                            self.settingsStore.model.playlistMode = .full
                        }
                    }
                    self.preflightInProgress = !self.preflightTasksByURL.isEmpty
                    let refreshedTokens = self.latestInputAnalysis.rows.map(\.token)
                    if !refreshedTokens.isEmpty {
                        let refreshedAnalysis = URLParser.analyze(tokens: refreshedTokens)
                        self.latestInputAnalysis = self.applySafetyPolicyPreview(to: refreshedAnalysis)
                    }
                    self.updateLargePlaylistRequirement()
                }
            }
        }
        preflightInProgress = !preflightTasksByURL.isEmpty
    }

    private func updateLargePlaylistRequirement() {
        let playlistCount = siteCapabilities.playlistCount ?? 0
        largePlaylistConfirmationRequired =
            siteCapabilities.isPlaylistDetected &&
            settingsStore.model.playlistMode == .full &&
            playlistCount > 50 &&
            !hasConfirmedLargePlaylistStart
    }

    private func preflightSnapshot(for url: String) -> SiteCapabilitySnapshot? {
        preflightSnapshotsByURL[url]
    }

    private func urlLooksLikePlaylist(_ url: String) -> Bool {
        guard let components = URLComponents(string: url) else { return false }
        if components.path.lowercased().contains("playlist") {
            return true
        }
        return components.queryItems?.contains(where: { $0.name.caseInsensitiveCompare("list") == .orderedSame }) == true
    }

    func startDownload(urls: [String], source: DownloadStartSource = .userInput) {
        guard !urls.isEmpty else {
            latestInputAnalysis = .empty
            return
        }
        lastErrorMessage = nil
        lastErrorCategory = nil
        pendingInteractionEvent = nil

        let rawAnalysis = URLParser.analyze(tokens: urls)
        triggerPreflightIfNeeded(for: rawAnalysis)
        let policyAnalysis = applySafetyPolicyPreview(to: rawAnalysis)
        latestInputAnalysis = policyAnalysis
        updateLargePlaylistRequirement()
        let effectiveBlockedLinks = policyAnalysis.blockedLinks
        let effectiveReadyLinks = policyAnalysis.readyLinks

        guard !effectiveReadyLinks.isEmpty else {
            if !effectiveBlockedLinks.isEmpty && rawAnalysis.invalidLinks.isEmpty {
                let firstBlockedURL = effectiveBlockedLinks.first ?? policyAnalysis.blockedLinks.first
                let blockingOutcome = firstBlockedURL.map(evaluateSafety(for:)) ?? SafetyEvaluationOutcome(
                    decision: .block,
                    reasonCode: .adultDomainHeuristic,
                    message: "Blocked by current safety policy.",
                    matchedValue: nil
                )
                recordSafetyAudit(
                    decision: blockingOutcome.decision,
                    reasonCode: blockingOutcome.reasonCode,
                    domain: firstBlockedURL.flatMap { safetyPolicyEngine.normalizedDomain(fromURLString: $0) },
                    extractorKey: firstBlockedURL.flatMap { preflightSnapshot(for: $0)?.extractorKey },
                    overrideUsed: strictOverrideInEffect,
                    note: "All queued URLs blocked by safety policy: \(blockingOutcome.message)"
                )
                pendingInteractionEvent = .showMissingDependency(
                    message: "All URLs are blocked by the adult-content safety policy. Remove blocked URLs and retry."
                )
            } else if effectiveBlockedLinks.isEmpty {
                pendingInteractionEvent = .showMissingDependency(
                    message: "No valid URLs found. Enter at least one valid http(s) URL."
                )
            } else {
                pendingInteractionEvent = .showMissingDependency(
                    message: "No allowed URLs found. Invalid or blocked URLs cannot be queued."
                )
            }
            return
        }

        if !rawAnalysis.invalidLinks.isEmpty || !effectiveBlockedLinks.isEmpty {
            for blockedURL in effectiveBlockedLinks {
                let outcome = evaluateSafety(for: blockedURL)
                recordSafetyAudit(
                    decision: outcome.decision,
                    reasonCode: outcome.reasonCode,
                    domain: safetyPolicyEngine.normalizedDomain(fromURLString: blockedURL),
                    extractorKey: preflightSnapshot(for: blockedURL)?.extractorKey,
                    overrideUsed: strictOverrideInEffect,
                    note: outcome.message
                )
            }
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
            let resolvedTools = try resolveToolPathsForExecution()
            self.toolPaths = resolvedTools
            let autoStart = settingsStore.model.jobStartPolicy == .autoAfterValidation
            enqueue(urls: effectiveReadyLinks, tools: resolvedTools, autoStart: autoStart, source: source)
            strictOverrideStatusMessage = nil
        } catch {
            lastErrorMessage = error.localizedDescription
            lastErrorCategory = .missingTool
            settingsStore.didCompleteOnboarding = false
            pendingInteractionEvent = .openOnboarding
        }
    }

    private func applySafetyPolicyPreview(to analysis: URLInputAnalysis) -> URLInputAnalysis {
        safetyBlockReasonsByURL.removeAll()

        var blockedSet = Set(analysis.blockedLinks)
        for blocked in analysis.blockedLinks {
            let outcome = evaluateSafety(for: blocked)
            safetyBlockReasonsByURL[blocked] = outcome.message
        }

        for link in analysis.readyLinks {
            let outcome = evaluateSafety(for: link)
            if outcome.decision == .block {
                blockedSet.insert(link)
                safetyBlockReasonsByURL[link] = outcome.message
            }
        }

        guard !blockedSet.isEmpty else {
            return analysis
        }

        let updatedRows = analysis.rows.map { row -> URLInputRow in
            if row.state == .valid && blockedSet.contains(row.token) {
                return URLInputRow(id: row.id, token: row.token, state: .blocked)
            }
            return row
        }

        let ready = analysis.readyLinks.filter { !blockedSet.contains($0) }
        var blocked = updatedRows
            .filter { $0.state == .blocked }
            .map(\.token)
        for token in analysis.blockedLinks where !blocked.contains(token) {
            blocked.append(token)
        }

        return URLInputAnalysis(
            rows: updatedRows,
            readyLinks: ready,
            invalidLinks: analysis.invalidLinks,
            duplicateLinks: analysis.duplicateLinks,
            blockedLinks: blocked
        )
    }

    private func evaluateSafety(for url: String) -> SafetyEvaluationOutcome {
        let snapshot = preflightSnapshot(for: url)
        let extractorKey = snapshot?.extractorKey
        let resolvedDomain = snapshot?.domain
        let title = snapshot?.title
        let description = snapshot?.descriptionText
        let tags = snapshot?.tags ?? []
        let ageLimit = snapshot?.ageLimit
        let usedGenericExtractor = (extractorKey?.lowercased() == "generic")
        let context = SafetyEvaluationContext(
            url: url,
            resolvedDomain: resolvedDomain,
            extractorKey: extractorKey,
            title: title,
            description: description,
            tags: tags,
            ageLimit: ageLimit,
            usedGenericExtractor: usedGenericExtractor
        )
        return safetyPolicyEngine.evaluate(
            mode: enforcedSafetyMode(settingsStore.model.safetyMode),
            policy: settingsStore.model.safetyPolicy,
            context: context
        )
    }

    private func enforcedSafetyMode(_ configured: SafetyMode) -> SafetyMode {
        let resolved = configured == .off ? .balanced : configured
        if resolved == .strictAllowlistOnly, strictOverrideInEffect {
            return .balanced
        }
        return resolved
    }

    private var strictOverrideInEffect: Bool {
        settingsStore.model.safetyMode == .strictAllowlistOnly && pinService.isOverrideActive()
    }

    private func recordSafetyAudit(
        decision: PolicyDecision,
        reasonCode: SafetyReasonCode,
        domain: String?,
        extractorKey: String?,
        overrideUsed: Bool,
        note: String?
    ) {
        guard let safetyAuditStore else { return }
        let saved = safetyAuditStore.append(
            SafetyAuditEvent(
                timestamp: nowProvider(),
                mode: settingsStore.model.safetyMode,
                decision: decision,
                reasonCode: reasonCode,
                domain: domain,
                extractorKey: extractorKey,
                overrideUsed: overrideUsed,
                note: note
            )
        )
        if !saved {
            lastErrorMessage = "Safety audit persistence failed."
            lastErrorCategory = .disk
        }
        refreshSafetyAuditEvents()
    }

    private func formatDuration(_ seconds: TimeInterval) -> String {
        let clamped = max(0, Int(seconds.rounded()))
        let minutes = clamped / 60
        let remainder = clamped % 60
        if minutes > 0 {
            return "\(minutes)m \(remainder)s"
        }
        return "\(remainder)s"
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

    var recentSiteDomains: [String] {
        let domains = historyEntries.compactMap { URLComponents(string: $0.sourceURL)?.host?.lowercased() }
        return Array(Set(domains)).sorted()
    }

    var supportedSiteHealthHints: [SupportedSiteHealthHint] {
        let favoriteDomains = Set(siteProfiles.map { $0.domain.lowercased() })
        return siteHealthHintService.deriveHints(
            from: historyEntries,
            favoriteDomains: favoriteDomains
        )
    }

    var detectedSiteProfile: SiteProfile? {
        guard let domain = siteCapabilities.domain?.lowercased() else { return nil }
        return siteProfiles.first(where: { $0.domain.lowercased() == domain })
    }

    func refreshSiteProfiles() {
        siteProfiles = siteProfileStore.loadAll()
    }

    func refreshQueuePlanning() {
        let state = queuePlanningStore.load()
        queueTemplates = state.templates
        queueSchedulePolicy = state.schedulePolicy
    }

    @discardableResult
    func upsertQueueTemplate(
        id: UUID? = nil,
        name: String,
        maxConcurrentDownloads: Int,
        connectionsCount: Int,
        bandwidthLimitKBps: Int,
        rememberOnResume: Bool
    ) -> Bool {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else { return false }
        let resolvedID = id ?? queueTemplates.first(where: {
            $0.name.caseInsensitiveCompare(normalizedName) == .orderedSame
        })?.id ?? UUID()
        let template = QueueTemplate(
            id: resolvedID,
            name: normalizedName,
            maxConcurrentDownloads: maxConcurrentDownloads,
            connectionsCount: connectionsCount,
            bandwidthLimitKBps: bandwidthLimitKBps,
            rememberOnResume: rememberOnResume,
            updatedAt: nowProvider()
        )
        queueTemplates.removeAll { $0.id == template.id }
        queueTemplates.append(template)
        queueTemplates.sort { lhs, rhs in
            if lhs.updatedAt != rhs.updatedAt {
                return lhs.updatedAt > rhs.updatedAt
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        let saved = persistQueuePlanning()
        if !saved {
            queueSchedulingStatusMessage = "Queue template save failed."
        } else {
            queueSchedulingStatusMessage = "Queue template '\(template.name)' saved."
        }
        return saved
    }

    @discardableResult
    func removeQueueTemplate(id: UUID) -> Bool {
        let previousCount = queueTemplates.count
        queueTemplates.removeAll { $0.id == id }
        if queueSchedulePolicy.selectedTemplateID == id {
            queueSchedulePolicy.selectedTemplateID = nil
        }
        guard queueTemplates.count != previousCount else { return true }
        let saved = persistQueuePlanning()
        if !saved {
            queueSchedulingStatusMessage = "Queue template removal failed."
        } else {
            queueSchedulingStatusMessage = "Queue template removed."
        }
        return saved
    }

    @discardableResult
    func applyQueueTemplate(id: UUID) -> Bool {
        guard let template = queueTemplates.first(where: { $0.id == id }) else { return false }
        var settings = settingsStore.model
        applyQueueTemplate(template, to: &settings)
        settingsStore.model = settings
        queueSchedulingStatusMessage = "Applied template '\(template.name)'."
        return true
    }

    @discardableResult
    func updateQueueSchedulePolicy(
        enabled: Bool,
        startHour: Int,
        endHour: Int,
        allowedWeekdaysCSV: String,
        selectedTemplateID: UUID?
    ) -> Bool {
        let weekdays = normalizedWeekdays(fromCSV: allowedWeekdaysCSV)
        queueSchedulePolicy = QueueSchedulePolicy(
            enabled: enabled,
            startHour: max(0, min(23, startHour)),
            endHour: max(0, min(24, endHour)),
            allowedWeekdays: weekdays,
            selectedTemplateID: selectedTemplateID
        )
        let saved = persistQueuePlanning()
        if !saved {
            queueSchedulingStatusMessage = "Queue schedule update failed."
        } else {
            queueSchedulingStatusMessage = enabled
                ? "Queue schedule updated."
                : "Queue schedule disabled."
        }
        return saved
    }

    var queueSchedulePolicyWeekdaysCSV: String {
        queueSchedulePolicy.allowedWeekdays
            .sorted()
            .map(String.init)
            .joined(separator: ",")
    }

    var queueScheduleStatusSummary: String {
        guard queueSchedulePolicy.enabled else { return "Disabled" }
        return "Active \(queueSchedulePolicy.startHour):00-\(queueSchedulePolicy.endHour):00, weekdays \(queueSchedulePolicyWeekdaysCSV)"
    }

    @discardableResult
    func upsertSiteProfile(
        domain: String,
        preset: SmartPreset,
        playlistMode: PlaylistMode,
        subtitleLanguage: String?,
        preferredFormatSelector: String?,
        preferredFormatSort: String?
    ) -> Bool {
        let profile = SiteProfile(
            domain: domain,
            defaultPreset: preset,
            defaultPlaylistMode: playlistMode,
            defaultSubtitleLanguage: subtitleLanguage?.trimmingCharacters(in: .whitespacesAndNewlines),
            preferredFormatSelector: preferredFormatSelector?.trimmingCharacters(in: .whitespacesAndNewlines),
            preferredFormatSort: preferredFormatSort?.trimmingCharacters(in: .whitespacesAndNewlines),
            updatedAt: nowProvider()
        )
        let saved = siteProfileStore.upsert(profile)
        refreshSiteProfiles()
        if !saved {
            lastErrorMessage = "Site profile persistence failed."
            lastErrorCategory = .disk
        }
        return saved
    }

    @discardableResult
    func removeSiteProfile(domain: String) -> Bool {
        let removed = siteProfileStore.remove(domain: domain)
        refreshSiteProfiles()
        if !removed {
            lastErrorMessage = "Site profile removal failed."
            lastErrorCategory = .disk
        }
        return removed
    }

    func filteredHistoryEntries(query: String) -> [DownloadHistoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return historyEntries }
        let needle = trimmed.lowercased()
        return historyEntries.filter { entry in
            entry.sourceURL.lowercased().contains(needle) ||
            entry.outputFolder.lowercased().contains(needle) ||
            (entry.finalFilePath?.lowercased().contains(needle) ?? false) ||
            (entry.errorMessage?.lowercased().contains(needle) ?? false)
        }
    }

    func filteredHistoryEntries(
        query: String,
        status: HistoryStatusFilter,
        siteQuery: String,
        dateScope: HistoryDateScope
    ) -> [DownloadHistoryEntry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let domainNeedle = siteQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let now = nowProvider()
        return historyEntries.filter { entry in
            guard status.matches(entry.lifecycleState) else { return false }
            guard dateScope.includes(entry.finishedAt, now: now) else { return false }

            if !domainNeedle.isEmpty {
                let host = URLComponents(string: entry.sourceURL)?.host?.lowercased() ?? ""
                guard host.contains(domainNeedle) else { return false }
            }

            guard !needle.isEmpty else { return true }
            return entry.sourceURL.lowercased().contains(needle) ||
                entry.outputFolder.lowercased().contains(needle) ||
                (entry.finalFilePath?.lowercased().contains(needle) ?? false) ||
                (entry.errorMessage?.lowercased().contains(needle) ?? false)
        }
    }

    var historySiteDomains: [String] {
        let domains = historyEntries.compactMap {
            URLComponents(string: $0.sourceURL)?.host?.lowercased()
        }
        return Array(Set(domains)).sorted()
    }

    @discardableResult
    func exportHistoryCSV(entries: [DownloadHistoryEntry], to url: URL) -> Bool {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        let header = [
            "id",
            "created_at",
            "finished_at",
            "source_url",
            "domain",
            "state",
            "output_folder",
            "final_file_path",
            "error_message",
            "duration_seconds",
            "file_size_bytes"
        ]
        var lines: [String] = [header.joined(separator: ",")]
        lines.reserveCapacity(entries.count + 1)
        for entry in entries {
            let domain = URLComponents(string: entry.sourceURL)?.host?.lowercased() ?? ""
            let row: [String] = [
                entry.id.uuidString,
                formatter.string(from: entry.createdAt),
                formatter.string(from: entry.finishedAt),
                entry.sourceURL,
                domain,
                entry.lifecycleState.rawValue,
                entry.outputFolder,
                entry.finalFilePath ?? "",
                sanitizeSensitiveText(entry.errorMessage ?? ""),
                entry.durationSeconds.map { String(format: "%.3f", $0) } ?? "",
                entry.fileSizeBytes.map(String.init) ?? ""
            ]
            lines.append(row.map(escapeCSVField).joined(separator: ","))
        }
        let payload = lines.joined(separator: "\n")
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try payload.write(to: url, atomically: true, encoding: .utf8)
            return true
        } catch {
            lastErrorMessage = "History CSV export failed: \(error.localizedDescription)"
            lastErrorCategory = .disk
            return false
        }
    }

    @discardableResult
    func exportHistoryCSVViaPanel(entries: [DownloadHistoryEntry]) -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "history-export.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.title = "Export History CSV"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        return exportHistoryCSV(entries: entries, to: url)
    }

    func filteredSupportedSiteHealthHints(query: String) -> [SupportedSiteHealthHint] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return supportedSiteHealthHints }
        let needle = trimmed.lowercased()
        return supportedSiteHealthHints.filter { hint in
            hint.domain.lowercased().contains(needle) ||
            hint.status.rawValue.contains(needle) ||
            (hint.isFavorite && "favorite".contains(needle))
        }
    }

    func clearHistory() {
        if !historyStore.clear() {
            lastErrorMessage = "History persistence failed (clear)."
            lastErrorCategory = .disk
            return
        }
        refreshHistory()
    }

    func revealHistoryItem(_ entry: DownloadHistoryEntry) {
        if let finalFilePath = entry.finalFilePath, !finalFilePath.isEmpty {
            historyURLOpener(URL(fileURLWithPath: finalFilePath))
        } else {
            historyURLOpener(URL(fileURLWithPath: entry.outputFolder))
        }
    }

    func redownloadHistoryItem(_ entry: DownloadHistoryEntry) {
        var model = settingsStore.model
        if !entry.outputFolder.isEmpty {
            model.outputFolder = entry.outputFolder
            settingsStore.model = model
        }
        startDownload(urls: [entry.sourceURL], source: .historyRerun)
    }

    func copyHistoryCommand(_ entry: DownloadHistoryEntry) {
        guard let command = entry.commandSummary, !command.isEmpty else { return }
        historyClipboardWriter(command)
    }

    func allowDomainInStrict(_ domain: String) {
        let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return }
        var policy = settingsStore.model.safetyPolicy
        let alreadyAllowed = policy.allowlistDomains.contains {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(normalized) == .orderedSame
        }
        guard !alreadyAllowed else { return }
        policy.allowlistDomains.append(normalized)
        settingsStore.model.safetyPolicy = policy
    }

    func refreshSafetyAuditEvents(limit: Int = 100) {
        safetyAuditEvents = safetyAuditStore?.recent(limit: limit).reversed() ?? []
    }

    var queuedPayloadCount: Int {
        queuedJobsByID.count
    }

    func retryQueueItem(_ itemID: UUID) {
        guard let index = queueItems.firstIndex(where: { $0.id == itemID }) else { return }
        guard queueItems[index].state == .failed || queueItems[index].state == .canceled || queueItems[index].state == .paused else { return }
        queueItems[index].state = .queued
        queueItems[index].lastErrorMessage = nil
        persistSnapshot(for: itemID)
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
            persistSnapshot(for: queueItemID)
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
        let isActiveRunningItem = activeQueueID == itemID &&
            queueItems.contains(where: { $0.id == itemID && ($0.state == .running || $0.state == .canceling) })

        if isActiveRunningItem {
            removedQueueIDs.insert(itemID)
            pendingRemovalQueueIDs.insert(itemID)
            if let index = queueItems.firstIndex(where: { $0.id == itemID }) {
                queueItems[index].state = .canceling
                queueItems[index].lastErrorMessage = nil
            }
            runner.cancel()
            return
        }

        persistQueueMutation(action: "remove-item") {
            try queueScheduler?.remove(jobID: itemID)
        }
        purgeQueueItem(itemID)
        refreshQueueRunningState()
        if !isQueueRunning {
            stopQueueAfterCurrent = false
            isQueuePaused = false
            settingsStore.model.pauseQueueAfterCurrent = false
        }
    }

    func applySmartPreset(_ preset: SmartPreset) {
        selectedPreset = preset
        var settings = settingsStore.model
        applySmartPreset(preset, to: &settings)
        settingsStore.model = settings
    }

    private func applySmartPreset(_ preset: SmartPreset, to settings: inout SettingsModel) {
        switch preset {
        case .fast:
            settings.mediaType = .videoWithAudio
            settings.videoQuality = .max720
            settings.outputRecipe = .defaultVideo
            settings.performanceProfile = .batterySaver
            settings.concurrentDownloads = 1
            settings.fragments = 4
            settings.connectionsCount = 4
            settings.rateLimit = "2M"
        case .balanced:
            settings.mediaType = .videoWithAudio
            settings.videoQuality = .max1080
            settings.outputRecipe = .defaultVideo
            settings.performanceProfile = .balanced
            settings.concurrentDownloads = 2
            settings.fragments = 4
            settings.connectionsCount = 4
            settings.rateLimit = nil
        case .bestQuality:
            settings.mediaType = .videoWithAudio
            settings.videoQuality = .best
            settings.outputRecipe = .defaultVideo
            settings.performanceProfile = .highThroughput
            settings.concurrentDownloads = 3
            settings.fragments = 8
            settings.connectionsCount = 8
            settings.rateLimit = nil
        case .audioOnly:
            settings.mediaType = .audioOnly
            settings.audioFormat = .mp3
            settings.outputRecipe = .defaultAudio
            settings.performanceProfile = .balanced
            settings.concurrentDownloads = 2
            settings.fragments = 4
            settings.connectionsCount = 4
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
            return "--format 720p --profile unstable --concurrent-fragments 4 --limit-rate 2M"
        case .balanced:
            return "--format 1080p --profile normal --concurrent-fragments 4 --parallel 2"
        case .bestQuality:
            return "--format best --profile fast-lan --concurrent-fragments 8 --parallel 3"
        case .audioOnly:
            return "--extract-audio --audio-format mp3 --profile normal --parallel 2"
        }
    }

    func inspectFormatsForPrimaryURL() {
        guard let url = latestInputAnalysis.readyLinks.first else {
            formatInspectorStatus = "Enter a valid URL first."
            formatInspectorOptions = []
            return
        }
        let scan = currentToolScan(forceRefresh: true)
        let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        let ytDlpURL = FileManager.default.isExecutableFile(atPath: managedURL.path) ? managedURL : scan.ytDlp

        formatInspectorInProgress = true
        formatInspectorStatus = "Inspecting formats..."
        formatInspectorOptions = []
        Task { [weak self] in
            guard let self else { return }
            do {
                let options = try await formatInspectorService.inspect(url: url, ytDlpURL: ytDlpURL)
                await MainActor.run {
                    self.formatInspectorOptions = options
                    self.formatInspectorStatus = "Found \(options.count) formats."
                    self.formatInspectorInProgress = false
                }
            } catch {
                await MainActor.run {
                    self.formatInspectorStatus = error.localizedDescription
                    self.formatInspectorInProgress = false
                }
            }
        }
    }

    func applyFormatInspectorSelection(_ option: FormatInspectorOption) {
        settingsStore.model.customFormatSelector = option.formatID
        if settingsStore.model.customFormatSort == nil || settingsStore.model.customFormatSort?.isEmpty == true {
            settingsStore.model.customFormatSort = "res,br"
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
            openExternalURL("https://github.com/yt-dlp/yt-dlp/wiki/FAQ#how-do-i-pass-cookies-to-yt-dlp")
        case .network:
            settingsStore.model.concurrentDownloads = settingsStore.model.appMode == .casual ? 2 : 1
            settingsStore.model.fragments = max(1, min(settingsStore.model.fragments, 8))
            settingsStore.model.aria2cConnections = max(1, min(settingsStore.model.aria2cConnections, 4))
        case .extractor:
            Task { await checkForEngineUpdate() }
        case .disk:
            openDownloadsFolder()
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
        let paste = readClipboardText()
        let urls = URLParser.split(raw: paste)
        startDownload(urls: urls)
    }

    func readClipboardText() -> String {
        NSPasteboard.general.string(forType: .string) ?? ""
    }

    func writeClipboardText(_ value: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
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
        queueSchedulingStatusMessage = nil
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
            persistSnapshot(for: activeQueueID)
        }
        runner.cancel()
    }

    func pauseQueueItem(_ itemID: UUID) {
        guard let index = queueItems.firstIndex(where: { $0.id == itemID }) else { return }
        if activeQueueID == itemID {
            queueItems[index].state = .paused
            runSnapshotsByJobID[itemID] = DownloadJobRunSnapshot(
                startedAt: runSnapshotsByJobID[itemID]?.startedAt ?? nowProvider(),
                endedAt: nil,
                exitCode: nil,
                wasUserPaused: true
            )
            persistQueueMutation(action: "pause-item-active") {
                try queueScheduler?.markQueuedIfAvailable(jobID: itemID)
            }
            persistSnapshot(for: itemID)
            runner.pause()
            return
        }
        if queueItems[index].state == .queued {
            queueItems[index].state = .paused
            runSnapshotsByJobID[itemID] = DownloadJobRunSnapshot(
                startedAt: runSnapshotsByJobID[itemID]?.startedAt,
                endedAt: nil,
                exitCode: nil,
                wasUserPaused: true
            )
            persistQueueMutation(action: "pause-item-queued") {
                try queueScheduler?.markQueuedIfAvailable(jobID: itemID)
            }
            persistSnapshot(for: itemID)
            refreshQueueRunningState()
        }
    }

    func resumeQueueItem(_ itemID: UUID) {
        guard let index = queueItems.firstIndex(where: { $0.id == itemID }) else { return }
        guard queueItems[index].state == .paused || queueItems[index].state == .failed || queueItems[index].state == .canceled else {
            return
        }
        let resumable = isJobResumable(jobID: itemID)
        queueItems[index].state = .queued
        queueItems[index].lastErrorMessage = resumable ? nil : "No partial file found. Restarting from beginning."
        persistQueueMutation(action: "resume-item") {
            try queueScheduler?.markQueuedIfAvailable(jobID: itemID)
        }
        persistSnapshot(for: itemID)
        stopQueueAfterCurrent = false
        isQueuePaused = false
        settingsStore.model.pauseQueueAfterCurrent = false
        refreshQueueRunningState()
        startNextQueuedJobIfNeeded()
    }

    func cancelQueueItem(_ itemID: UUID) {
        guard let index = queueItems.firstIndex(where: { $0.id == itemID }) else { return }
        if activeQueueID == itemID {
            queueItems[index].state = .canceling
            persistQueueMutation(action: "cancel-item-active") {
                try queueScheduler?.markCanceled(jobID: itemID)
            }
            persistSnapshot(for: itemID)
            runner.cancel()
            return
        }
        queueItems[index].state = .canceled
        queueItems[index].lastErrorMessage = nil
        persistQueueMutation(action: "cancel-item") {
            try queueScheduler?.markCanceled(jobID: itemID)
        }
        persistSnapshot(for: itemID)
        refreshQueueRunningState()
    }

    func removeAndDeletePartialFiles(for itemID: UUID) {
        let partialPaths = discoverPartialPaths(jobID: itemID)
        removeQueueItem(itemID)
        deletePartialFiles(atPaths: partialPaths)
        cleanupTemporaryArtifacts(for: itemID)
    }

    func dismissCompletionDialog() {
        showingCompletionDialog = false
        completionDialogFileName = ""
        completionDialogFileSize = ""
        completionDialogFilePath = nil
    }

    func openCompletionDialogFolder() {
        guard let completionDialogFilePath else { return }
        let fileURL = URL(fileURLWithPath: completionDialogFilePath)
        NSWorkspace.shared.activateFileViewerSelecting([fileURL])
    }

    func openCompletionDialogFile() {
        guard let completionDialogFilePath else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: completionDialogFilePath))
    }

    func openFileForQueueItem(_ itemID: UUID) {
        guard let record = persistedJobRecords[itemID], let path = record.finalFilePath else { return }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    func openFolderForQueueItem(_ itemID: UUID) {
        if let record = persistedJobRecords[itemID], let path = record.finalFilePath {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
            return
        }
        if let item = queueItems.first(where: { $0.id == itemID }) {
            NSWorkspace.shared.open(URL(fileURLWithPath: item.outputFolder))
        }
    }

    func logFileURL(for job: DownloadJob) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
            .appendingPathComponent(job.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }

    private func logFileURL(forJobID jobID: UUID) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
            .appendingPathComponent(jobID.uuidString, isDirectory: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }

    private func latestRunLogURL() -> URL? {
        if let currentJob {
            let currentURL = logFileURL(for: currentJob)
            if FileManager.default.fileExists(atPath: currentURL.path) {
                return currentURL
            }
        }

        if let activeQueueID {
            let activeURL = logFileURL(forJobID: activeQueueID)
            if FileManager.default.fileExists(atPath: activeURL.path) {
                return activeURL
            }
        }

        let queueCandidates = queueItems
            .sorted(by: { $0.createdAt > $1.createdAt })
            .map(\.id)
        for jobID in queueCandidates {
            let url = logFileURL(forJobID: jobID)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        for entry in historyEntries {
            let url = logFileURL(forJobID: entry.id)
            if FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }

        return nil
    }

    var hasRunLogAvailable: Bool {
        latestRunLogURL() != nil
    }

    func viewLog() {
        guard let runLogURL = latestRunLogURL() else {
            lastErrorMessage = "No run log is available yet."
            lastErrorCategory = .unknown
            return
        }
        NSWorkspace.shared.open(runLogURL)
    }

    func viewInstallLog() {
        NSWorkspace.shared.open(installLogURL())
    }

    func refreshLiveRunLogTail(limit: Int = 80) {
        guard let runLogURL = latestRunLogURL(),
              let raw = try? String(contentsOf: runLogURL, encoding: .utf8)
        else {
            liveRunLogTail = []
            liveRunLogPath = nil
            return
        }

        let lines = raw
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .suffix(max(1, limit))
            .map { sanitizeSensitiveText(String($0)) }
        liveRunLogTail = Array(lines)
        liveRunLogPath = runLogURL.path
    }

    func copyDebugInfoToClipboard() {
        let payload = debugInfoPayload()
        writeClipboardText(payload)
    }

    @discardableResult
    func exportSupportBundle() -> URL? {
        do {
            let runLogURL = latestRunLogURL()
            let request = SupportBundleRequest(
                debugInfoPayload: debugInfoPayload(),
                installLogURL: installLogURL(),
                runLogURL: runLogURL
            )
            return try supportBundleBuilder.exportBundle(request: request)
        } catch {
            return nil
        }
    }

    @discardableResult
    func exportAndOpenSupportBundle() -> Bool {
        guard let bundleURL = exportSupportBundle() else { return false }
        externalURLOpener(bundleURL)
        return true
    }

    @discardableResult
    func exportSafetyPolicyBundle(to url: URL) -> Bool {
        let bundle = SafetyPolicyBundle.makeDefault(
            safetyMode: settingsStore.model.safetyMode,
            policy: settingsStore.model.safetyPolicy,
            now: nowProvider()
        )
        do {
            let data = try safetyPolicyBundleService.encode(bundle)
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: url, options: .atomic)
            safetyPolicyBundleStatusMessage = "Safety policy bundle exported."
            return true
        } catch {
            safetyPolicyBundleStatusMessage = "Safety policy export failed: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func importSafetyPolicyBundle(from url: URL) -> Bool {
        do {
            let data = try Data(contentsOf: url)
            let bundle = try safetyPolicyBundleService.decode(data)
            settingsStore.model.safetyMode = bundle.safetyMode
            settingsStore.model.safetyPolicy = bundle.policy
            refreshSafetyAuditEvents()
            safetyPolicyBundleStatusMessage = "Safety policy bundle imported."
            return true
        } catch {
            safetyPolicyBundleStatusMessage = "Safety policy import failed: \(error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func exportSafetyPolicyBundleViaPanel() -> Bool {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "safety-policy-bundle-v1.json"
        panel.allowedContentTypes = [.json]
        panel.title = "Export Safety Policy Bundle"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        return exportSafetyPolicyBundle(to: url)
    }

    @discardableResult
    func importSafetyPolicyBundleViaPanel() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.json]
        panel.title = "Import Safety Policy Bundle"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        return importSafetyPolicyBundle(from: url)
    }

    func requestOnboarding() {
        NotificationCenter.default.post(name: AppViewModel.openOnboardingNotification, object: nil)
    }

    func openDownloadsFolder() {
        downloadsFolderOpener(URL(fileURLWithPath: settingsStore.model.outputFolder))
    }

    func checkForAppUpdates() {
        appUpdateStatus = appUpdateService.availabilityDescription
        appUpdateService.checkForUpdates()
    }

    func runUpdateAll() {
        runUpdateAll(forceImmediate: false)
    }

    private func runUpdateAll(forceImmediate: Bool) {
        if updateAllInFlight || installState == .running {
            updateAllStatus = "Update all already running"
            return
        }

        if updateActionsDeferredUntilQueueIdle, !forceImmediate {
            deferredUpdateAllAction = true
            let queuedMessage = "Update all queued until queue is idle"
            updateAllStatus = queuedMessage
            installLastLine = queuedMessage
            return
        }

        deferredUpdateAllAction = false
        updateAllInFlight = true
        updateAllLastSummary = ""
        updateAllStatus = "Running update all..."

        let appSummary: String
        if appUpdateReady {
            checkForAppUpdates()
            appSummary = "Triggered app update check (Sparkle handles prompt/apply)."
        } else {
            appSummary = "App updates unavailable: \(appUpdateStatus)"
        }

        updateAllRunSession = UpdateAllRunSession(startedAt: nowProvider(), appSummary: appSummary)
        updateAllLastSummary = "App: \(appSummary)"
        executeManagedDependencyAction(.updateAll, forceImmediate: true)
    }

    func triggerEngineUpdateCheck() {
        if updateActionsDeferredUntilQueueIdle {
            deferredEngineUpdateAction = .check
            engineUpdateStatus = "Engine update check queued until queue is idle"
            return
        }
        Task { await checkForEngineUpdate() }
    }

    func triggerEngineUpdateApply() {
        if updateActionsDeferredUntilQueueIdle {
            deferredEngineUpdateAction = .apply
            engineUpdateStatus = "Engine update install queued until queue is idle"
            return
        }
        Task { await applyPendingEngineUpdate() }
    }

    private func checkForEngineUpdate() async {
        if updateActionsDeferredUntilQueueIdle {
            engineUpdateStatus = "Engine update check deferred until queue is idle"
            return
        }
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
                    persistJobStoreMutation(action: "engine-upsert-check") {
                        try jobStore?.upsertEngineUpdateState(
                            channel: selectedChannel,
                            version: engineVersion,
                            etag: refreshedETag
                        )
                    }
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
        if updateActionsDeferredUntilQueueIdle {
            engineUpdateStatus = "Engine update application deferred until queue is idle"
            return
        }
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
            persistJobStoreMutation(action: "engine-upsert-apply") {
                try jobStore?.upsertEngineUpdateState(
                    channel: pendingChannel,
                    version: release.version,
                    etag: release.etag
                )
            }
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
        return ToolPaths(
            ytDlp: managedURL,
            ffmpeg: tools.ffmpeg,
            aria2c: tools.aria2c,
            deno: tools.deno,
            node: tools.node
        )
    }

    private func resolveToolPathsForExecution() throws -> ToolPaths {
        do {
            let located = try toolLocator.locate()
            return applyManagedEnginePreference(tools: located)
        } catch {
            let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
            guard FileManager.default.isExecutableFile(atPath: managedURL.path) else {
                throw error
            }

            let scan = currentToolScan(forceRefresh: true)
            guard let ffmpeg = scan.ffmpeg else {
                throw error
            }
            return ToolPaths(
                ytDlp: managedURL,
                ffmpeg: ffmpeg,
                aria2c: scan.aria2c,
                deno: toolLocator.locateDeno(),
                node: toolLocator.locateNode()
            )
        }
    }

    private func restorePersistedQueue() {
        guard let jobStore else { return }
        let stored: [PersistedDownloadJob]
        do {
            stored = try jobStore.fetchPendingJobs()
        } catch {
            lastErrorMessage = "Queue persistence failed (restore-load): \(error.localizedDescription)"
            lastErrorCategory = .disk
            return
        }
        var restoredItems: [QueueItem] = []
        for item in stored {
            var restoredJob = item.job
            if isLegacyRedactedPersistedJob(restoredJob) {
                let restoreMessage = "Job cannot be resumed from redacted payload. Requeue the original URL."
                persistJobStoreMutation(action: "restore-redacted") {
                    try jobStore.updateState(jobID: restoredJob.id, state: .failed, lastError: restoreMessage)
                }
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
                persistJobStoreMutation(action: "restore-redacted-secrets") {
                    try jobStore.updateState(jobID: restoredJob.id, state: .failed, lastError: restoreMessage)
                }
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
                persistJobStoreMutation(action: "restore-requeue") {
                    try jobStore.updateState(jobID: restoredJob.id, state: .queued, lastError: nil)
                }
            }
            queuedJobsByID[restoredJob.id] = restoredJob
            let queueItem = QueueItem(
                id: restoredJob.id,
                url: restoredJob.urls.first ?? "",
                outputFolder: restoredJob.outputFolder,
                createdAt: restoredJob.createdAt,
                attemptCount: item.attemptCount,
                state: queueState,
                lastErrorMessage: item.lastError
            )
            restoredItems.append(queueItem)
            seedPersistenceRecord(for: restoredJob)
        }
        queueItems = restoredItems
        refreshQueueRunningState()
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
            "Queue templates: \(queueTemplates.count)",
            "Queue schedule: \(queueScheduleStatusSummary)",
            "History size: \(historyEntries.count)",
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

    private func siteProfile(for snapshot: SiteCapabilitySnapshot?, url: String) -> SiteProfile? {
        let domain = snapshot?.domain?.lowercased() ?? URLComponents(string: url)?.host?.lowercased()
        guard let domain else { return nil }
        return siteProfiles.first(where: { $0.domain.lowercased() == domain })
    }

    private func scheduledQueueTemplate() -> QueueTemplate? {
        guard let selectedTemplateID = queueSchedulePolicy.selectedTemplateID else { return nil }
        return queueTemplates.first(where: { $0.id == selectedTemplateID })
    }

    private func applySiteProfile(_ profile: SiteProfile, to settings: inout SettingsModel) {
        applySmartPreset(profile.defaultPreset, to: &settings)
        settings.playlistMode = profile.defaultPlaylistMode
        if let subtitleLanguage = profile.defaultSubtitleLanguage, !subtitleLanguage.isEmpty {
            settings.subtitleLanguage = subtitleLanguage
        }
        if let preferredFormatSelector = profile.preferredFormatSelector, !preferredFormatSelector.isEmpty {
            settings.customFormatSelector = preferredFormatSelector
        }
        if let preferredFormatSort = profile.preferredFormatSort, !preferredFormatSort.isEmpty {
            settings.customFormatSort = preferredFormatSort
        }
    }

    private func applyQueueTemplate(_ template: QueueTemplate, to settings: inout SettingsModel) {
        settings.concurrentDownloads = max(1, min(4, template.maxConcurrentDownloads))
        settings.connectionsCount = max(1, min(8, template.connectionsCount))
        settings.bandwidthLimitKBps = max(0, template.bandwidthLimitKBps)
        settings.rememberOnResume = template.rememberOnResume
        // Ensure custom profile when template drives explicit transfer controls.
        settings.performanceProfile = .custom
    }

    private func queueScheduleAllowsAutoStart(at date: Date = Date()) -> Bool {
        queueSchedulePolicy.isActive(at: date)
    }

    private func queueScheduleBlockMessage(at date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE HH:mm"
        return "Queue auto-start deferred by schedule (\(formatter.string(from: date)))."
    }

    private func normalizedWeekdays(fromCSV raw: String) -> [Int] {
        let parsed = raw
            .split(separator: ",")
            .compactMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .filter { (1...7).contains($0) }
        let deduped = Array(Set(parsed)).sorted()
        return deduped.isEmpty ? Array(1...7) : deduped
    }

    private func persistQueuePlanning() -> Bool {
        let saved = queuePlanningStore.save(
            QueuePlanningState(
                templates: queueTemplates,
                schedulePolicy: queueSchedulePolicy
            )
        )
        if !saved {
            lastErrorMessage = "Queue planning persistence failed."
            lastErrorCategory = .disk
        }
        return saved
    }

    private func requiresEJSRemoteComponents(url: String, snapshot: SiteCapabilitySnapshot?) -> Bool {
        if let extractor = snapshot?.extractorKey?.lowercased(), extractor.contains("youtube") {
            return true
        }
        guard let host = URLComponents(string: url)?.host?.lowercased() else {
            return false
        }
        return host.contains("youtube.com") || host.contains("youtu.be")
    }

    private func validateEJSTrustPolicy(url: String, snapshot: SiteCapabilitySnapshot?) -> EJSTrustValidationError? {
        guard requiresEJSRemoteComponents(url: url, snapshot: snapshot) else {
            return nil
        }
        switch ejsPolicyValidator.validate(remoteComponent: "ejs:github", sourceHost: "github.com") {
        case .success:
            return nil
        case .failure(let error):
            return error
        }
    }

    private func enqueue(urls: [String], tools: ToolPaths, autoStart: Bool, source: DownloadStartSource) {
        var queuedAny = false
        var skippedDuplicates = 0
        for url in urls {
            let incomingKey = URLParser.canonicalURLKey(for: url)
            let alreadyQueued = queueItems.contains {
                URLParser.canonicalURLKey(for: $0.url) == incomingKey &&
                ($0.state == .queued || $0.state == .running || $0.state == .canceling || $0.state == .paused || $0.state == .success)
            }
            if alreadyQueued, source != .historyRerun {
                skippedDuplicates += 1
                continue
            }
            let snapshot = preflightSnapshot(for: url)
            if let ejsError = validateEJSTrustPolicy(url: url, snapshot: snapshot) {
                lastErrorMessage = ejsError.userMessage
                lastErrorCategory = .extractor
                pendingInteractionEvent = .showMissingDependency(message: ejsError.userMessage)
                continue
            }
            let playlistDetected = snapshot?.isPlaylistDetected ?? urlLooksLikePlaylist(url)
            var effectiveSettings = settingsStore.model
            if let profile = siteProfile(for: snapshot, url: url) {
                applySiteProfile(profile, to: &effectiveSettings)
            }
            if let template = scheduledQueueTemplate() {
                applyQueueTemplate(template, to: &effectiveSettings)
            }
            if playlistDetected {
                if effectiveSettings.playlistMode == .single {
                    effectiveSettings.playlistMode = .full
                    settingsStore.model.playlistMode = .full
                }
            } else if effectiveSettings.playlistMode != .single {
                effectiveSettings.playlistMode = .single
                effectiveSettings.playlistStart = nil
                effectiveSettings.playlistEnd = nil
            }
            let job = JobFactory.makeJob(urls: [url], settings: effectiveSettings)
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
                lastErrorCategory = .disk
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
            seedPersistenceRecord(for: mutableJob)
            let commandSummary = makeCommandSummary(job: mutableJob, tools: tools)
            commandSummaryByJobID[mutableJob.id] = commandSummary
            if var record = persistedJobRecords[mutableJob.id] {
                record.commandSummary = commandSummary
                persistedJobRecords[mutableJob.id] = record
            }
            do {
                try queueScheduler?.enqueue(mutableJob)
            } catch {
                let message = "Queue persistence failed (enqueue-item): \(error.localizedDescription)"
                lastErrorMessage = message
                lastErrorCategory = .disk
                queueItems.removeAll { $0.id == mutableJob.id }
                queuedJobsByID[mutableJob.id] = nil
                persistedJobRecords[mutableJob.id] = nil
                runSnapshotsByJobID[mutableJob.id] = nil
                commandSummaryByJobID[mutableJob.id] = nil
                finalFilePathByJobID[mutableJob.id] = nil
                persistAllSnapshots()
                continue
            }
            queuedAny = true
        }
        if skippedDuplicates > 0 {
            pendingInteractionEvent = .showMissingDependency(
                message: "Already in queue/completed. Use Redownload for explicit rerun."
            )
        }
        if queuedAny {
            if autoStart {
                if queueScheduleAllowsAutoStart(at: nowProvider()) {
                    queueSchedulingStatusMessage = nil
                    stopQueueAfterCurrent = false
                    isQueuePaused = false
                    settingsStore.model.pauseQueueAfterCurrent = false
                    isQueueRunning = true
                    startNextQueuedJobIfNeeded()
                } else {
                    queueSchedulingStatusMessage = queueScheduleBlockMessage(at: nowProvider())
                    stopQueueAfterCurrent = true
                    isQueuePaused = true
                    settingsStore.model.pauseQueueAfterCurrent = true
                    if activeQueueID == nil {
                        isQueueRunning = false
                    }
                }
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

    private func bindRunnerEventStream() {
        runner.eventObserver = { [weak self] event in
            DispatchQueue.main.async {
                self?.handleRunnerEvent(event)
            }
        }
    }

    private func handleRunnerEvent(_ event: ProgressEvent) {
        guard let activeQueueID else { return }
        switch event {
        case .download(let payload):
            guard var record = persistedJobRecords[activeQueueID] else { return }
            if let snapshot = parseProgressSnapshot(from: payload.rawLine, fallback: record.lastProgress) {
                record.lastProgress = snapshot
                persistedJobRecords[activeQueueID] = record
            }
        case .metadata(let metadata):
            guard let finalPath = parseAfterMovePath(from: metadata) else { return }
            finalFilePathByJobID[activeQueueID] = finalPath
            if var record = persistedJobRecords[activeQueueID] {
                record.finalFilePath = finalPath
                record.expectedFileName = URL(fileURLWithPath: finalPath).lastPathComponent
                persistedJobRecords[activeQueueID] = record
            }
        case .postProcess, .raw:
            break
        }
    }

    private func bindSettingsState() {
        settingsStore.$model
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.normalizeTransferSettingsIfNeeded()
            }
            .store(in: &cancellables)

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

        settingsStore.$model
            .map { SafetyConfigSnapshot(mode: $0.safetyMode, policy: $0.safetyPolicy) }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                guard let self else { return }
                if snapshot.mode == .off {
                    self.settingsStore.model.safetyMode = .balanced
                }
                self.strictOverrideStatusMessage = nil
                self.pinService.clearOverride()
                let tokens = self.latestInputAnalysis.rows.map(\.token)
                let refreshed = URLParser.analyze(tokens: tokens)
                self.latestInputAnalysis = self.applySafetyPolicyPreview(to: refreshed)
            }
            .store(in: &cancellables)

        settingsStore.$model
            .map(\.appMode)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                // appMode affects panelVisibility, so we trigger a refresh.
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        settingsStore.$model
            .map(\.activeExperiments)
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { experiments in
                ABTestingService.shared.setFlags(experiments)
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
        persistQueueMutation(action: "mark-postprocessing") {
            try queueScheduler?.markPostProcessing(jobID: activeQueueID)
        }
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

    private func persistJobStoreMutation(action: String, _ mutation: () throws -> Void) {
        do {
            try mutation()
        } catch {
            let message = "Storage persistence failed (\(action)): \(error.localizedDescription)"
            lastErrorMessage = message
            lastErrorCategory = .disk
        }
    }

    private func normalizeTransferSettingsIfNeeded() {
        var settings = settingsStore.model
        var changed = false

        let boundedFragments = max(1, min(settings.fragments, 8))
        if settings.fragments != boundedFragments {
            settings.fragments = boundedFragments
            changed = true
        }

        let boundedAria2Connections = max(1, min(settings.aria2cConnections, 8))
        if settings.aria2cConnections != boundedAria2Connections {
            settings.aria2cConnections = boundedAria2Connections
            changed = true
        }

        let boundedConnectionsCount = max(1, min(settings.connectionsCount, 8))
        if settings.connectionsCount != boundedConnectionsCount {
            settings.connectionsCount = boundedConnectionsCount
            changed = true
        }

        if settings.appMode == .casual {
            if settings.concurrentDownloads != 2 {
                settings.concurrentDownloads = 2
                changed = true
            }
        } else {
            let boundedConcurrentDownloads = max(1, min(settings.concurrentDownloads, 4))
            if settings.concurrentDownloads != boundedConcurrentDownloads {
                settings.concurrentDownloads = boundedConcurrentDownloads
                changed = true
            }
        }

        if changed {
            settingsStore.model = settings
        }
    }

    private func startNextQueuedJobIfNeeded() {
        if stopQueueAfterCurrent {
            if !queueItems.contains(where: { $0.state == .queued }) {
                stopQueueAfterCurrent = false
                isQueuePaused = false
                settingsStore.model.pauseQueueAfterCurrent = false
                runDeferredDependencyActionIfNeeded()
            }
            isQueueRunning = false
            return
        }
        if queueSchedulePolicy.enabled && !queueScheduleAllowsAutoStart(at: nowProvider()) {
            queueSchedulingStatusMessage = queueScheduleBlockMessage(at: nowProvider())
            stopQueueAfterCurrent = true
            isQueuePaused = true
            settingsStore.model.pauseQueueAfterCurrent = true
            isQueueRunning = false
            return
        } else if queueSchedulePolicy.enabled {
            queueSchedulingStatusMessage = nil
        }
        guard runner.state == .idle || runner.state == .success || runner.state == .error || runner.state == .canceled || runner.state == .paused else {
            return
        }
        // Keep queue execution deterministic: only one queue item is active at a time.
        guard activeQueueID == nil else { return }
        guard let nextIndex = queueItems.firstIndex(where: { $0.state == .queued }) else {
            isQueueRunning = false
            isQueuePaused = false
            settingsStore.model.pauseQueueAfterCurrent = false
            runDeferredDependencyActionIfNeeded()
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
        runSnapshotsByJobID[queueItemID] = DownloadJobRunSnapshot(
            startedAt: nowProvider(),
            endedAt: nil,
            exitCode: nil,
            wasUserPaused: false
        )
        persistSnapshot(for: queueItemID)
        scheduleSnapshotTimerIfNeeded()

        guard let job = queuedJobsByID[queueItemID] else {
            queueItems[nextIndex].state = .failed
            queueItems[nextIndex].lastErrorMessage = "Job payload missing."
            activeQueueID = nil
            return
        }
        persistQueueMutation(action: "begin-run-attempt") {
            try queueScheduler?.incrementAttempt(jobID: queueItemID)
            try queueScheduler?.markFetchingInfo(jobID: queueItemID)
            try queueScheduler?.markPreparing(jobID: queueItemID)
            try queueScheduler?.markDownloading(jobID: queueItemID)
        }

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
            toolPaths = try resolveToolPathsForExecution()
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
            scheduleSnapshotTimerIfNeeded()
            startNextQueuedJobIfNeeded()
        }

        if removedQueueIDs.contains(id) {
            if pendingRemovalQueueIDs.contains(id) {
                persistQueueMutation(action: "remove-active-item") {
                    try queueScheduler?.remove(jobID: id)
                }
            }
            pendingRemovalQueueIDs.remove(id)
            removedQueueIDs.remove(id)
            purgeQueueItem(id)
            return
        }

        guard let index = queueItems.firstIndex(where: { $0.id == id }) else { return }
        var historyState: DownloadJobLifecycleState = .failed
        var historyErrorMessage: String?

        switch result {
        case .success:
            queueItems[index].state = .success
            queueItems[index].lastErrorMessage = nil
            lastErrorMessage = nil
            lastErrorCategory = nil
            persistQueueMutation(action: "mark-completed") {
                try queueScheduler?.markCompleted(jobID: id)
            }
            cleanupTemporaryArtifacts(for: id)
            if job.openFolderWhenDone {
                NSWorkspace.shared.open(URL(fileURLWithPath: job.outputFolder))
            }
            DownloadNotificationService.shared.notifySuccess(outputFolder: job.outputFolder, logPath: logURL.path)
            let finalPath = finalFilePathByJobID[id] ??
                persistedJobRecords[id]?.finalFilePath ??
                finalFilePathFromLog(logURL)
            if settingsStore.model.showCompletionDialog, let finalPath {
                showCompletionDialog(path: finalPath)
            }
            if let existingRecord = persistedJobRecords[id] {
                var updated = existingRecord
                updated.finalFilePath = finalPath ?? existingRecord.finalFilePath
                updated.expectedFileName = (finalPath ?? existingRecord.finalFilePath).map { URL(fileURLWithPath: $0).lastPathComponent }
                if updated.commandSummary == nil {
                    updated.commandSummary = commandSummaryByJobID[id]
                }
                persistedJobRecords[id] = updated
            }
            runSnapshotsByJobID[id] = DownloadJobRunSnapshot(
                startedAt: runSnapshotsByJobID[id]?.startedAt,
                endedAt: nowProvider(),
                exitCode: 0,
                wasUserPaused: runSnapshotsByJobID[id]?.wasUserPaused ?? false
            )
            queuedJobsByID[id] = nil
            historyState = .completed
            historyErrorMessage = nil
        case .failure(let error):
            let nsError = error as NSError
            let isPaused = nsError.code == 3 || error.localizedDescription.localizedCaseInsensitiveContains("paused")
            let isCanceled = (error as NSError).code == 2 ||
                error.localizedDescription.localizedCaseInsensitiveContains("canceled") ||
                queueItems[index].state == .canceling

            if isPaused {
                queueItems[index].state = .paused
                queueItems[index].lastErrorMessage = nil
                lastErrorMessage = nil
                lastErrorCategory = nil
                runSnapshotsByJobID[id] = DownloadJobRunSnapshot(
                    startedAt: runSnapshotsByJobID[id]?.startedAt,
                    endedAt: nowProvider(),
                    exitCode: nsError.code == 0 ? 3 : Int32(nsError.code),
                    wasUserPaused: true
                )
                persistQueueMutation(action: "mark-queued-after-pause") {
                    try queueScheduler?.markQueuedIfAvailable(jobID: id)
                }
                historyState = .canceled
                historyErrorMessage = nil
                persistSnapshot(for: id)
                break
            }

            if isCanceled {
                queueItems[index].state = .canceled
                queueItems[index].lastErrorMessage = nil
                lastErrorMessage = nil
                lastErrorCategory = nil
                persistQueueMutation(action: "mark-canceled") {
                    try queueScheduler?.markCanceled(jobID: id)
                }
                runSnapshotsByJobID[id] = DownloadJobRunSnapshot(
                    startedAt: runSnapshotsByJobID[id]?.startedAt,
                    endedAt: nowProvider(),
                    exitCode: nsError.code == 0 ? 2 : Int32(nsError.code),
                    wasUserPaused: runSnapshotsByJobID[id]?.wasUserPaused ?? false
                )
                historyState = .canceled
                historyErrorMessage = nil
                persistSnapshot(for: id)
                break
            }

            let category = categorizeError(error: error, lastLine: runner.lastLine)
            if shouldAutoRetryWithReducedConnections(
                error: error,
                lastLine: runner.lastLine,
                category: category,
                queueItem: queueItems[index],
                job: job
            ),
               let reducedJob = reducedConnectionRetryJob(from: job) {
                queuedJobsByID[id] = reducedJob
                queueItems[index].state = .queued
                queueItems[index].lastErrorMessage = "Network throttling detected. Retrying with fewer connections."
                lastErrorMessage = queueItems[index].lastErrorMessage
                lastErrorCategory = .network
                persistQueueMutation(action: "mark-queued-after-retry") {
                    try queueScheduler?.markQueuedIfAvailable(jobID: id)
                }
                runSnapshotsByJobID[id] = DownloadJobRunSnapshot(
                    startedAt: runSnapshotsByJobID[id]?.startedAt,
                    endedAt: nowProvider(),
                    exitCode: Int32(nsError.code),
                    wasUserPaused: runSnapshotsByJobID[id]?.wasUserPaused ?? false
                )
                persistSnapshot(for: id)
                return
            }

            queueItems[index].state = .failed
            queueItems[index].lastErrorMessage = error.localizedDescription
            lastErrorMessage = error.localizedDescription
            lastErrorCategory = category
            persistQueueMutation(action: "mark-failed") {
                try queueScheduler?.markFailed(jobID: id, message: error.localizedDescription)
            }
            cleanupTemporaryArtifacts(for: id)
            DownloadNotificationService.shared.notifyFailure(message: error.localizedDescription, logPath: logURL.path)
            runSnapshotsByJobID[id] = DownloadJobRunSnapshot(
                startedAt: runSnapshotsByJobID[id]?.startedAt,
                endedAt: nowProvider(),
                exitCode: Int32(nsError.code),
                wasUserPaused: runSnapshotsByJobID[id]?.wasUserPaused ?? false
            )
            historyState = .failed
            historyErrorMessage = error.localizedDescription
        }

        persistSnapshot(for: id)
        recordHistoryEntry(
            job: job,
            state: historyState,
            errorMessage: historyErrorMessage,
            logURL: logURL
        )
    }

    private func purgeQueueItem(_ itemID: UUID) {
        queueItems.removeAll { $0.id == itemID }
        queuedJobsByID[itemID] = nil
        persistedJobRecords[itemID] = nil
        runSnapshotsByJobID[itemID] = nil
        commandSummaryByJobID[itemID] = nil
        finalFilePathByJobID[itemID] = nil
        persistAllSnapshots(critical: true)
    }

    private func categorizeError(error: Error, lastLine: String) -> DownloadErrorCategory {
        let combined = "\(error.localizedDescription) \(lastLine)".lowercased()
        if combined.contains("missing tool") || combined.contains("not found") || combined.contains("no such file") {
            return .missingTool
        }
        if combined.contains("cookie") || combined.contains("sign in") || combined.contains("login") || combined.contains("403") {
            return .auth
        }
        if combined.contains("network") ||
            combined.contains("timed out") ||
            combined.contains("connection") ||
            combined.contains("temporary failure") ||
            combined.contains("429") ||
            combined.contains("too many requests") ||
            combined.contains("rate limit") ||
            combined.contains("throttl") {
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

    private func shouldAutoRetryWithReducedConnections(
        error: Error,
        lastLine: String,
        category: DownloadErrorCategory,
        queueItem: QueueItem,
        job: DownloadJob
    ) -> Bool {
        guard category == .network else { return false }
        guard queueItem.attemptCount <= 1 else { return false }
        guard job.fragments > 4 || job.aria2cConnections > 4 || job.concurrentDownloads > 1 else { return false }
        let combined = "\(error.localizedDescription) \(lastLine)".lowercased()
        let throttlingMarkers = [
            "429",
            "too many requests",
            "rate limit",
            "throttl",
            "slow down"
        ]
        return throttlingMarkers.contains(where: { combined.contains($0) })
    }

    private func reducedConnectionRetryJob(from job: DownloadJob) -> DownloadJob? {
        let reducedFragments = max(4, min(8, max(1, job.fragments / 2)))
        let reducedAria2Connections = max(4, min(8, max(1, job.aria2cConnections / 2)))
        let reducedConcurrency = max(1, min(2, job.concurrentDownloads))

        guard reducedFragments < job.fragments ||
            reducedAria2Connections < job.aria2cConnections ||
            reducedConcurrency < job.concurrentDownloads
        else {
            return nil
        }

        var reduced = job
        reduced.fragments = reducedFragments
        reduced.aria2cConnections = reducedAria2Connections
        reduced.concurrentDownloads = reducedConcurrency
        return reduced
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

    private func deletePartialFiles(atPaths paths: [String]) {
        for path in paths where !path.isEmpty {
            try? FileManager.default.removeItem(atPath: path)
        }
    }

    private func refreshHistory() {
        historyPage = 0
        let firstPage = historyStore.loadPage(page: historyPage, pageSize: historyPageSize)
        historyEntries = firstPage
        hasMoreHistory = firstPage.count == historyPageSize
    }

    func loadMoreHistory() {
        guard hasMoreHistory else { return }
        historyPage += 1
        let nextPage = historyStore.loadPage(page: historyPage, pageSize: historyPageSize)
        historyEntries.append(contentsOf: nextPage)
        hasMoreHistory = nextPage.count == historyPageSize
    }

    private func recordHistoryEntry(
        job: DownloadJob,
        state: DownloadJobLifecycleState,
        errorMessage: String?,
        logURL: URL
    ) {
        let finishedAt = nowProvider()
        let runSnapshot = runSnapshotsByJobID[job.id]
        let startedAt = runSnapshot?.startedAt ?? job.createdAt
        let endedAt = runSnapshot?.endedAt ?? finishedAt
        let finalPath = persistedJobRecords[job.id]?.finalFilePath ??
            finalFilePathByJobID[job.id] ??
            finalFilePathFromLog(logURL)
        let commandSummary = persistedJobRecords[job.id]?.commandSummary ??
            commandSummaryByJobID[job.id] ??
            commandSummaryFromLog(logURL)
        let entry = DownloadHistoryEntry(
            id: job.id,
            createdAt: job.createdAt,
            finishedAt: finishedAt,
            sourceURL: job.urls.first ?? "",
            outputFolder: job.outputFolder,
            finalFilePath: finalPath,
            lifecycleState: state,
            errorMessage: errorMessage,
            commandSummary: commandSummary,
            durationSeconds: max(0, endedAt.timeIntervalSince(startedAt)),
            fileSizeBytes: fileSizeBytes(atPath: finalPath)
        )
        if !historyStore.append(entry) {
            lastErrorMessage = "History persistence failed (append)."
            lastErrorCategory = .disk
        }
        finalFilePathByJobID[job.id] = nil
        commandSummaryByJobID[job.id] = nil
        refreshHistory()
    }

    private func finalFilePathFromLog(_ logURL: URL) -> String? {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
            if let parsed = parseAfterMovePath(from: String(line)) {
                return parsed
            }
        }
        return nil
    }

    private func commandSummaryFromLog(_ logURL: URL) -> String? {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let value = String(line)
            guard value.hasPrefix("Command: ") else { continue }
            return sanitizeSensitiveText(String(value.dropFirst("Command: ".count)))
        }
        return nil
    }

    private func makeCommandSummary(job: DownloadJob, tools: ToolPaths) -> String {
        let builder = CommandBuilder()
        let plan = builder.build(job: job, tools: tools)
        let command = "yt-dlp \(plan.args.joined(separator: " ")) -- \(job.urls.joined(separator: " "))"
        return sanitizeSensitiveText(command)
    }

    private func parseAfterMovePath(from metadataLine: String) -> String? {
        let marker = "after_move:FILE="
        guard metadataLine.hasPrefix(marker) else { return nil }
        let path = String(metadataLine.dropFirst(marker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        return path.isEmpty ? nil : path
    }

    private func fileSizeBytes(atPath path: String?) -> Int64? {
        guard let path, !path.isEmpty else { return nil }
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path) else { return nil }
        if let number = attributes[.size] as? NSNumber {
            return number.int64Value
        }
        if let value = attributes[.size] as? Int64 {
            return value
        }
        return nil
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
            if job.concurrentDownloads >= 3 || job.fragments >= 8 {
                scores[.bestQuality, default: 0] += 1
            }

            if job.videoQuality == .max720 || job.videoQuality == .max480 || job.videoQuality == .max360 {
                scores[.fast, default: 0] += 2
            }
            if job.rateLimit != nil || job.fragments <= 4 {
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
        supportLogRedactor.redact(input)
    }

    private func sanitizeSensitiveText(_ input: String) -> String {
        logRedactor.redact(input)
    }

    private func escapeCSVField(_ raw: String) -> String {
        let sanitized = sanitizeSensitiveText(raw)
        if sanitized.contains(",") || sanitized.contains("\"") || sanitized.contains("\n") || sanitized.contains("\r") {
            return "\"\(sanitized.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return sanitized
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
}

extension AppViewModel {
    func downloadDetails(for itemID: UUID) -> DownloadDetailsViewModel? {
        guard let queueItem = queueItems.first(where: { $0.id == itemID }) else { return nil }
        guard let record = persistedJobRecords[itemID] else { return nil }

        let isActive = activeQueueID == itemID
        let progressSnapshot = isActive
            ? parseProgressSnapshot(from: runner.lastLine, fallback: record.lastProgress)
            : record.lastProgress
        let effectivePercent = isActive && runner.progressPercent > 0
            ? runner.progressPercent
            : (progressSnapshot?.percent ?? record.lastProgress?.percent ?? 0)
        let downloadedBytes = progressSnapshot?.downloadedBytes ?? record.lastProgress?.downloadedBytes ?? 0
        let totalBytes = progressSnapshot?.totalBytes ?? record.lastProgress?.totalBytes ?? 0
        let onDiskSize = fileSizeBytes(atPath: record.finalFilePath) ?? 0
        let resolvedTotalBytes = max(totalBytes, onDiskSize)
        let resolvedDownloadedBytes = max(downloadedBytes, onDiskSize)
        let resolvedPercent = queueItem.state == .success && resolvedTotalBytes > 0 ? 100 : effectivePercent
        let speedBps = progressSnapshot?.speedBps ?? record.lastProgress?.speedBps ?? 0
        let etaSec = progressSnapshot?.etaSec ?? record.lastProgress?.etaSec
        let fileName = record.expectedFileName ??
            record.finalFilePath.map { URL(fileURLWithPath: $0).lastPathComponent } ??
            URL(string: queueItem.url)?.lastPathComponent.nonEmpty ??
            "download-\(itemID.uuidString.prefix(8))"
        let stateText = queueStateTitle(queueItem.state)
        let resumable = isJobResumable(jobID: itemID)
        let connectionsCount = max(1, record.connectionsCount)
        let segments = segmentLevels(for: resolvedPercent, state: queueItem.state, connectionsCount: connectionsCount)
        let rows = connectionRows(for: queueItem.state, connectionsCount: connectionsCount, percent: resolvedPercent)
        let pauseOrResumeLabel: String = queueItem.state == .paused ? "Resume" : "Pause"

        return DownloadDetailsViewModel(
            jobID: itemID,
            title: detailsWindowTitle(state: queueItem.state, percent: resolvedPercent, fileName: fileName),
            status: stateText,
            percent: resolvedPercent,
            downloadedBytes: resolvedDownloadedBytes,
            totalBytes: resolvedTotalBytes,
            speedBps: speedBps,
            etaSec: etaSec,
            fileSizeDisplay: readableByteCount(resolvedTotalBytes),
            fileName: fileName,
            finalFilePath: record.finalFilePath,
            sourceURL: queueItem.url,
            resumable: resumable,
            connectionsCount: connectionsCount,
            segments: segments,
            connectionRows: rows,
            showCompletionDialog: settingsStore.model.showCompletionDialog,
            bandwidthLimitKBps: max(0, record.bandwidthLimitKBps),
            rememberOnResume: record.rememberOnResume,
            canPause: queueItem.state == .running,
            canResume: queueItem.state == .paused || queueItem.state == .failed || queueItem.state == .canceled,
            canCancel: queueItem.state == .queued || queueItem.state == .running || queueItem.state == .paused || queueItem.state == .canceling,
            pauseOrResumeLabel: pauseOrResumeLabel
        )
    }

    func applyDetailsOptions(jobID: UUID, bandwidthLimitKBps: Int, rememberOnResume: Bool, showCompletionDialog: Bool) {
        guard var record = persistedJobRecords[jobID] else { return }
        let normalizedLimit = max(0, bandwidthLimitKBps)
        record.bandwidthLimitKBps = normalizedLimit
        record.rememberOnResume = rememberOnResume
        persistedJobRecords[jobID] = record

        if var job = queuedJobsByID[jobID] {
            job.rateLimit = normalizedLimit > 0 ? "\(normalizedLimit)K" : nil
            queuedJobsByID[jobID] = job
        }

        settingsStore.model.bandwidthLimitKBps = normalizedLimit
        settingsStore.model.rememberOnResume = rememberOnResume
        settingsStore.model.showCompletionDialog = showCompletionDialog
        persistSnapshot(for: jobID)
    }

    func applyDetailsConnections(jobID: UUID, connectionsCount: Int, rememberOnResume: Bool) {
        guard var record = persistedJobRecords[jobID] else { return }
        let normalizedConnections = max(1, min(connectionsCount, 8))
        record.connectionsCount = normalizedConnections
        record.rememberOnResume = rememberOnResume
        persistedJobRecords[jobID] = record

        if var job = queuedJobsByID[jobID] {
            job.fragments = normalizedConnections
            job.aria2cConnections = min(8, normalizedConnections)
            queuedJobsByID[jobID] = job
        }

        settingsStore.model.connectionsCount = normalizedConnections
        settingsStore.model.rememberOnResume = rememberOnResume
        persistSnapshot(for: jobID)
    }

    func isJobResumable(jobID: UUID) -> Bool {
        guard let record = persistedJobRecords[jobID] else { return false }
        guard record.resumeEnabled else { return false }
        guard record.lastRun.wasUserPaused else { return false }
        if preflightSnapshot(for: record.url)?.isLive == true {
            return false
        }
        let hasStarted = record.lastRun.startedAt != nil
        let discovered = discoverPartialPaths(jobID: jobID, includeOutputFolder: hasStarted)
        let knownPartialPaths = hasStarted ? record.partialPaths : []
        let hasExistingPartial = (knownPartialPaths + discovered)
            .contains { FileManager.default.fileExists(atPath: $0) }
        if !hasExistingPartial {
            return false
        }
        if settingsStore.model.appMode == .casual, record.lastProgress == nil {
            return false
        }
        return true
    }

    private func restorePersistedSnapshots() {
        let records = jobSnapshotStore.load()
        guard !records.isEmpty else { return }
        for record in records {
            persistedJobRecords[record.id] = record
            runSnapshotsByJobID[record.id] = record.lastRun
        }
        for idx in queueItems.indices {
            let id = queueItems[idx].id
            guard let record = persistedJobRecords[id] else { continue }
            if record.status == QueueItemState.paused.rawValue {
                let partialExists = (record.partialPaths + discoverPartialPaths(jobID: id)).contains { FileManager.default.fileExists(atPath: $0) }
                if partialExists {
                    queueItems[idx].state = .paused
                }
            }
            if queueItems[idx].lastErrorMessage == nil, let lastError = record.lastError {
                queueItems[idx].lastErrorMessage = lastError
            }
        }
        refreshQueueRunningState()
    }

    private func seedPersistenceRecord(for job: DownloadJob) {
        if persistedJobRecords[job.id] != nil {
            persistSnapshot(for: job.id)
            return
        }
        let record = makePersistenceRecord(job: job, current: nil)
        persistedJobRecords[job.id] = record
        runSnapshotsByJobID[job.id] = record.lastRun
        persistAllSnapshots()
    }

    private func persistSnapshot(for jobID: UUID) {
        if let job = queuedJobsByID[jobID] {
            let current = persistedJobRecords[jobID]
            let record = makePersistenceRecord(job: job, current: current)
            persistedJobRecords[jobID] = record
            runSnapshotsByJobID[jobID] = record.lastRun
            persistAllSnapshots()
            return
        }
        guard var existing = persistedJobRecords[jobID] else { return }
        if let queueItem = queueItems.first(where: { $0.id == jobID }) {
            existing.status = queueItem.state.rawValue
            existing.lastError = queueItem.lastErrorMessage
        }
        existing.partialPaths = discoverPartialPaths(jobID: jobID)
        existing.lastRun = runSnapshotsByJobID[jobID] ?? existing.lastRun
        if activeQueueID == jobID {
            existing.lastProgress = parseProgressSnapshot(from: runner.lastLine, fallback: existing.lastProgress)
        }
        persistedJobRecords[jobID] = existing
        persistAllSnapshots()
    }

    private func persistAllSnapshots(critical: Bool = false) {
        let records = persistedJobRecords.values
            .sorted(by: { $0.createdAt < $1.createdAt })

        if critical {
            snapshotPersistTask?.cancel()
            snapshotPersistTask = nil
            do {
                try jobSnapshotStore.saveSync(records)
            } catch {
                lastErrorMessage = "Job snapshot persistence failed: \(error.localizedDescription)"
                lastErrorCategory = .disk
            }
            return
        }

        let previousTask = snapshotPersistTask
        snapshotPersistTask = Task(priority: .background) { [weak self] in
            _ = await previousTask?.value
            guard !Task.isCancelled else { return }
            guard let self else { return }
            do {
                try await self.jobSnapshotStore.save(records)
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    self.lastErrorMessage = "Job snapshot persistence failed: \(error.localizedDescription)"
                    self.lastErrorCategory = .disk
                }
            }
        }
    }

    private func scheduleSnapshotTimerIfNeeded() {
        let shouldRun = activeQueueID != nil && (runner.state == .running || runner.state == .canceling || runner.state == .paused)
        if shouldRun {
            if snapshotTimer != nil {
                return
            }
            snapshotTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let active = self.activeQueueID else { return }
                    self.persistSnapshot(for: active)
                }
            }
            RunLoop.main.add(snapshotTimer!, forMode: .common)
            return
        }
        snapshotTimer?.invalidate()
        snapshotTimer = nil
    }

    private func refreshQueueRunningState() {
        isQueueRunning = queueItems.contains(where: { $0.state == .queued || $0.state == .running || $0.state == .canceling })
        scheduleSnapshotTimerIfNeeded()
    }

    private func showCompletionDialog(path: String) {
        completionDialogFilePath = path
        completionDialogFileName = URL(fileURLWithPath: path).lastPathComponent
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? NSNumber)?.int64Value ?? 0
        completionDialogFileSize = readableByteCount(size)
        showingCompletionDialog = true
    }

    private func parseProgressSnapshot(from rawLine: String, fallback: DownloadJobProgressSnapshot?) -> DownloadJobProgressSnapshot? {
        guard rawLine.hasPrefix("download:") else {
            return fallback
        }
        let payload = String(rawLine.dropFirst("download:".count))
        let values = parseDownloadProgressFields(from: payload)
        let percent = parsePercent(values["pc"] ?? values["_percent_str"] ?? values["percent"]) ?? fallback?.percent ?? 0
        let downloaded = parseInt64Value(values["dl"] ?? values["downloaded_bytes"] ?? values["downloaded"]) ?? fallback?.downloadedBytes ?? 0
        let total = parseInt64Value(values["tot"] ?? values["total_bytes"] ?? values["total"]) ?? fallback?.totalBytes ?? 0
        let speed = parseSpeedBps(values["spd"] ?? values["speed"] ?? values["_speed_str"]) ?? fallback?.speedBps ?? 0
        let eta = parseETASeconds(values["eta"] ?? values["_eta_str"]) ?? fallback?.etaSec
        return DownloadJobProgressSnapshot(
            percent: percent,
            downloadedBytes: downloaded,
            totalBytes: total,
            speedBps: speed,
            etaSec: eta,
            updatedAt: nowProvider()
        )
    }

    private func parseDownloadProgressFields(from payload: String) -> [String: String] {
        let trimmed = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{"),
           let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var mapped: [String: String] = [:]
            for (key, value) in json {
                if let string = value as? String {
                    mapped[key] = string
                } else if let number = value as? NSNumber {
                    mapped[key] = number.stringValue
                } else {
                    mapped[key] = "\(value)"
                }
            }
            return mapped
        }

        var fields: [String: String] = [:]
        for token in payload.split(separator: ":") {
            guard let separator = token.firstIndex(of: "=") else { continue }
            let key = String(token[..<separator])
            let value = String(token[token.index(after: separator)...])
            fields[key] = value
        }
        return fields
    }

    private func parsePercent(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        let normalized = raw.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(normalized)
    }

    private func parseInt64Value(_ raw: String?) -> Int64? {
        guard let raw else { return nil }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let integer = Int64(normalized) {
            return integer
        }
        if let floating = Double(normalized) {
            return Int64(floating)
        }
        return nil
    }

    private func parseETASeconds(_ raw: String?) -> Int? {
        guard let raw else { return nil }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let seconds = Int(normalized) {
            return max(0, seconds)
        }

        let components = normalized.split(separator: ":")
        guard components.count == 2 || components.count == 3 else { return nil }
        let values = components.compactMap { Int($0) }
        guard values.count == components.count else { return nil }
        if values.count == 2 {
            return max(0, values[0] * 60 + values[1])
        }
        return max(0, values[0] * 3600 + values[1] * 60 + values[2])
    }

    private func parseSpeedBps(_ raw: String?) -> Int64? {
        guard let raw else { return nil }
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty {
            return nil
        }
        if let direct = Int64(normalized) {
            return max(0, direct)
        }
        if let directDouble = Double(normalized) {
            return max(0, Int64(directDouble))
        }

        let compact = normalized.replacingOccurrences(of: " ", with: "").lowercased()
        guard compact.hasSuffix("/s") else { return nil }
        let suffixRemoved = String(compact.dropLast(2))
        guard let unitStart = suffixRemoved.firstIndex(where: { $0.isLetter }) else { return nil }
        let valuePart = String(suffixRemoved[..<unitStart])
        let unitPart = String(suffixRemoved[unitStart...])
        guard let value = Double(valuePart), value >= 0 else { return nil }

        let multipliers: [String: Double] = [
            "b": 1,
            "kb": 1_000,
            "mb": 1_000_000,
            "gb": 1_000_000_000,
            "tb": 1_000_000_000_000,
            "kib": 1_024,
            "mib": 1_048_576,
            "gib": 1_073_741_824,
            "tib": 1_099_511_627_776
        ]
        guard let multiplier = multipliers[unitPart] else { return nil }
        return Int64(value * multiplier)
    }

    private func makePersistenceRecord(job: DownloadJob, current: DownloadJobPersistenceRecord?) -> DownloadJobPersistenceRecord {
        let queueItem = queueItems.first(where: { $0.id == job.id })
        let currentProgress: DownloadJobProgressSnapshot? = {
            if activeQueueID == job.id {
                return parseProgressSnapshot(from: runner.lastLine, fallback: current?.lastProgress)
            }
            return current?.lastProgress
        }()
        let runSnapshot = runSnapshotsByJobID[job.id] ?? current?.lastRun ?? DownloadJobRunSnapshot(
            startedAt: nil,
            endedAt: nil,
            exitCode: nil,
            wasUserPaused: false
        )
        let currentRate = current?.bandwidthLimitKBps ?? 0
        let parsedRate = parseBandwidthLimit(job.rateLimit)
        let bandwidthLimit = parsedRate ?? currentRate
        let recordConnections = max(1, job.fragments)
        let expectedFileName = current?.expectedFileName ?? expectedFileNameFromTemplate(job.outputTemplate)
        let proxy = proxySummary(for: job)
        let cookiesFromBrowser = job.authMode == .cookiesFromBrowser ? job.browserName : nil
        let cookiesFilePath = job.authMode == .cookiesFile ? job.cookiesFilePath : nil
        let workingDirectory = tempArtifactsRootURL()
            .appendingPathComponent(job.id.uuidString, isDirectory: true)
            .path
        let partialPaths = discoverPartialPaths(jobID: job.id)
        let snapshot = job.urls.first.flatMap { preflightSnapshot(for: $0) }

        return DownloadJobPersistenceRecord(
            id: job.id,
            createdAt: job.createdAt,
            url: job.urls.first ?? "",
            title: current?.title ?? snapshot?.title,
            extractorKey: current?.extractorKey ?? snapshot?.extractorKey,
            domain: current?.domain ?? snapshot?.domain,
            status: queueItem?.state.rawValue ?? current?.status ?? QueueItemState.queued.rawValue,
            lastError: queueItem?.lastErrorMessage ?? current?.lastError,
            playlistMode: job.playlistMode,
            rangeFrom: job.playlistStart,
            rangeTo: job.playlistEnd,
            outputFolder: job.outputFolder,
            outputTemplate: job.outputTemplate,
            finalFilePath: current?.finalFilePath,
            commandSummary: current?.commandSummary ?? commandSummaryByJobID[job.id],
            expectedFileName: expectedFileName,
            overwritePolicy: job.outputConflictPolicy,
            safeFilenames: true,
            resumeEnabled: true,
            presetName: selectedPreset.rawValue,
            formatSelector: job.customFormatSelector ?? (job.mediaType == .audioOnly ? "ba[ext=m4a]/ba" : nil),
            formatSort: job.customFormatSort,
            customHTTPHeaders: nil,
            networkHeaderPolicy: job.networkHeaderPolicy,
            embedMetadata: job.embedMetadata,
            embedThumbnail: job.embedThumbnail,
            subtitlesMode: job.subtitleMode,
            subtitleLanguages: job.subtitleLanguage,
            embedSubtitles: job.embedSubtitles,
            convertSubtitlesTo: nil,
            chaptersMode: job.chaptersMode.rawValue,
            bandwidthLimitKBps: bandwidthLimit,
            connectionsCount: recordConnections,
            rememberOnResume: current?.rememberOnResume ?? settingsStore.model.rememberOnResume,
            proxy: proxy,
            cookiesFromBrowser: cookiesFromBrowser,
            cookiesFilePath: cookiesFilePath,
            workingDirectory: workingDirectory,
            partialPaths: partialPaths,
            lastProgress: currentProgress,
            lastRun: runSnapshot
        )
    }

    private func discoverPartialPaths(jobID: UUID, includeOutputFolder: Bool = true) -> [String] {
        let workingDirectory = tempArtifactsRootURL().appendingPathComponent(jobID.uuidString, isDirectory: true)
        var collected: [String] = []
        if let enumerator = FileManager.default.enumerator(at: workingDirectory, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let url as URL in enumerator {
                let lower = url.lastPathComponent.lowercased()
                if lower.contains(".part") || lower.contains(".frag") || lower.hasSuffix(".ytdl") {
                    collected.append(url.path)
                }
            }
        }
        if includeOutputFolder,
           let outputFolder = queueItems.first(where: { $0.id == jobID })?.outputFolder,
           let files = try? FileManager.default.contentsOfDirectory(atPath: outputFolder) {
            for name in files {
                let lower = name.lowercased()
                guard lower.contains(".part") || lower.contains(".frag") || lower.hasSuffix(".ytdl") else {
                    continue
                }
                collected.append(URL(fileURLWithPath: outputFolder).appendingPathComponent(name).path)
            }
        }
        return Array(Set(collected)).sorted()
    }

    private func parseBandwidthLimit(_ value: String?) -> Int? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasSuffix("k"), let numeric = Int(trimmed.dropLast()) {
            return max(0, numeric)
        }
        if trimmed.hasSuffix("m"), let numeric = Double(trimmed.dropLast()) {
            return max(0, Int(numeric * 1024))
        }
        if let numeric = Int(trimmed) {
            return max(0, numeric)
        }
        return nil
    }

    private func expectedFileNameFromTemplate(_ template: String) -> String? {
        guard !template.isEmpty else { return nil }
        return template
            .replacingOccurrences(of: "%(title)s", with: "download")
            .replacingOccurrences(of: "%(title).200B", with: "download")
            .replacingOccurrences(of: "%(id)s", with: "id")
            .replacingOccurrences(of: "%(ext)s", with: "mp4")
    }

    private func proxySummary(for job: DownloadJob) -> String? {
        guard let type = job.proxyType, type != .none else { return nil }
        guard let host = job.proxyAddress, !host.isEmpty else { return nil }
        let portValue = job.proxyPort ?? 0
        let port = portValue > 0 ? ":\(portValue)" : ""
        return "\(type.rawValue)://\(host)\(port)"
    }

    private func readableByteCount(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "Unknown" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        formatter.allowedUnits = [.useKB, .useMB, .useGB, .useTB]
        return formatter.string(fromByteCount: bytes)
    }

    private func detailsWindowTitle(state: QueueItemState, percent: Double, fileName: String) -> String {
        if state == .paused {
            return "Paused - \(fileName)"
        }
        if state == .running || state == .canceling {
            return "\(Int(percent.rounded()))%  \(fileName)"
        }
        return fileName
    }

    private func queueStateTitle(_ state: QueueItemState) -> String {
        switch state {
        case .queued:
            return "Queued"
        case .running:
            return "Downloading"
        case .paused:
            return "Paused"
        case .canceling:
            return "Canceling"
        case .success:
            return "Completed"
        case .failed:
            return "Failed"
        case .canceled:
            return "Canceled"
        }
    }

    private func segmentLevels(for percent: Double, state: QueueItemState, connectionsCount: Int) -> [Double] {
        guard connectionsCount > 0 else { return [] }
        if state == .failed || state == .canceled {
            return Array(repeating: 0.05, count: connectionsCount)
        }
        let normalized = max(0, min(percent, 100))
        let activeCount = max(1, Int((normalized / 100) * Double(connectionsCount)))
        return (0..<connectionsCount).map { index in
            if state == .paused {
                return index < activeCount ? 0.45 : 0.08
            }
            return index < activeCount ? 0.95 : 0.08
        }
    }

    private func connectionRows(for state: QueueItemState, connectionsCount: Int, percent: Double) -> [DownloadDetailsConnectionRow] {
        let normalizedPercent = max(0, min(percent, 100))
        let receivingCount = max(1, Int((normalizedPercent / 100) * Double(max(1, connectionsCount))))
        return (1...max(1, connectionsCount)).map { index in
            let status: String
            switch state {
            case .queued:
                status = "Waiting..."
            case .running:
                if runner.activityPhase == .preparing && index == 1 {
                    status = "SSL Handshaking..."
                } else if index <= receivingCount {
                    status = "Receiving..."
                } else {
                    status = "Waiting..."
                }
            case .paused:
                status = "Paused"
            case .canceling:
                status = "Canceling..."
            case .success:
                status = "Completed"
            case .failed:
                status = "Failed"
            case .canceled:
                status = "Canceled"
            }
            return DownloadDetailsConnectionRow(id: index, index: index, status: status)
        }
    }
}

private extension String {
    var nonEmpty: String? {
        isEmpty ? nil : self
    }
}

private final class DownloadJobSnapshotStore {
    private struct Payload: Codable {
        var schema: Int
        var jobs: [DownloadJobPersistenceRecord]
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let ioQueue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.jobsnapshotstore")

    init(fileManager: FileManager = .default) {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
        try? fileManager.createDirectory(at: appSupport, withIntermediateDirectories: true)
        fileURL = appSupport.appendingPathComponent("jobs_v3.json")
        encoder = JSONEncoder()
        decoder = JSONDecoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func load() -> [DownloadJobPersistenceRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        if let payload = try? decoder.decode(Payload.self, from: data), payload.schema == 3 {
            return payload.jobs
        }
        if let records = try? decoder.decode([DownloadJobPersistenceRecord].self, from: data) {
            return records
        }
        return []
    }

    func save(_ records: [DownloadJobPersistenceRecord]) async throws {
        try await withCheckedThrowingContinuation { continuation in
            ioQueue.async { [weak self] in
                guard let self else {
                    continuation.resume()
                    return
                }
                do {
                    try self.persist(records)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func saveSync(_ records: [DownloadJobPersistenceRecord]) throws {
        try ioQueue.sync {
            try persist(records)
        }
    }

    func clear() throws {
        try ioQueue.sync {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
            }
        }
    }

    private func persist(_ records: [DownloadJobPersistenceRecord]) throws {
        let payload = Payload(schema: 3, jobs: records)
        let data = try encoder.encode(payload)
        try data.write(to: fileURL, options: .atomic)
    }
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

    func installDependencies(mode: InstallMode) {
        if installState == .running { return }

        invalidateToolScanCache()
        guard !missingManagedDependenciesForInstall().isEmpty else {
            let alert = NSAlert()
            alert.messageText = "All managed dependencies are already installed"
            alert.informativeText = "Nothing to install."
            alert.addButton(withTitle: "OK")
            alert.runModal()
            return
        }

        switch mode {
        case .prefilledTerminal:
            openTerminalPrefilled(command: installCommandPreview())
        case .missingOnly:
            executeManagedDependencyAction(.installMissing)
        }
    }

    func updateDependencies(mode: InstallMode) {
        if installState == .running { return }

        invalidateToolScanCache()
        switch mode {
        case .prefilledTerminal:
            openTerminalPrefilled(command: updateCommandPreview())
        case .missingOnly:
            executeManagedDependencyAction(.updateAll)
        }
    }

    func installCommandPreview() -> String {
        let missing = missingManagedDependenciesForInstall()
        guard !missing.isEmpty else { return "All managed dependencies are installed" }
        let names = missing.map(\.displayName).joined(separator: ", ")
        return "Managed install from app bundle: \(names)"
    }

    func updateCommandPreview() -> String {
        return "Managed update-all from app bundle, then signed yt-dlp update check/apply."
    }

    private func missingManagedDependenciesForInstall() -> [ManagedDependencyIdentifier] {
        let toolScan = currentToolScan(forceRefresh: true)
        let dependencyScan = toolLocator.scanYtDlpRecommendedDependencies()
        let managedEngineURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        var missing: [ManagedDependencyIdentifier] = []

        if toolScan.ytDlp == nil && !FileManager.default.isExecutableFile(atPath: managedEngineURL.path) {
            missing.append(.ytDlp)
        }
        if toolScan.ffmpeg == nil {
            missing.append(.ffmpeg)
        }
        if dependencyScan.ffprobe == nil {
            missing.append(.ffprobe)
        }
        if dependencyScan.deno == nil {
            missing.append(.deno)
        }
        if dependencyScan.node == nil {
            missing.append(.node)
        }
        if toolScan.aria2c == nil {
            missing.append(.aria2c)
        }
        if dependencyRuntimeManager.managedBinaryURL(for: .atomicParsley) == nil {
            missing.append(.atomicParsley)
        }

        return missing
    }

    private func executeManagedDependencyAction(_ action: DeferredDependencyAction, forceImmediate: Bool = false) {
        if forceImmediate {
            deferredDependencyAction = nil
        }
        if updateActionsDeferredUntilQueueIdle, !forceImmediate {
            deferredDependencyAction = action
            switch action {
            case .installMissing:
                installLastLine = "Dependency install queued until queue is idle"
            case .updateAll:
                installLastLine = "Dependency update queued until queue is idle"
            }
            appendInstallDiagnostic(level: .info, message: installLastLine, suggestedAction: nil)
            return
        }

        deferredDependencyAction = nil
        installState = .running
        installLastLine = ""
        installDiagnostics = []

        let diagnosticsService = InstallDiagnosticsService(logURL: installLogURL())
        installDiagnosticsService = diagnosticsService
        let header = "===== \(ISO8601DateFormatter().string(from: Date())) ====="
        diagnosticsService.startSession(header: header)

        let actionLabel = managedDependencyActionLabel(for: action)
        let modeMessage = (action == .installMissing)
            ? installCommandPreview()
            : updateCommandPreview()
        appendInstallDiagnostic(level: .info, message: "Running \(actionLabel.lowercased()): \(modeMessage)", suggestedAction: nil)
        diagnosticsService.append(line: "Running \(actionLabel.lowercased()): \(modeMessage)")

        let selectedChannel = settingsStore.model.engineChannel
        let dependencyUpdateService = self.dependencyUpdateService
        DispatchQueue.global(qos: .userInitiated).async {
            let report: ManagedDependencyOperationReport
            do {
                switch action {
                case .installMissing:
                    report = try dependencyUpdateService.perform(mode: .installMissing, channel: selectedChannel, queueIsIdle: true)
                case .updateAll:
                    report = try dependencyUpdateService.perform(mode: .updateAll, channel: selectedChannel, queueIsIdle: true)
                }
            } catch {
                report = ManagedDependencyOperationReport(
                    mode: action == .installMissing ? .missingOnly : .updateAll,
                    results: [
                        ManagedDependencyResult(
                            dependency: .ytDlp,
                            status: .failed(reason: error.localizedDescription),
                            destinationURL: nil
                        )
                    ]
                )
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.handleManagedDependencyReport(
                    report,
                    action: action,
                    actionLabel: actionLabel,
                    diagnosticsService: diagnosticsService
                )
            }
        }
    }

    private func handleManagedDependencyReport(
        _ report: ManagedDependencyOperationReport,
        action: DeferredDependencyAction,
        actionLabel: String,
        diagnosticsService: InstallDiagnosticsService
    ) {
        for result in report.results {
            switch result.status {
            case .installed:
                let message = "Installed \(result.dependency.displayName) at \(result.destinationURL?.path ?? "managed location")."
                appendInstallDiagnostic(level: .info, message: message, suggestedAction: nil)
                diagnosticsService.append(line: message)
            case .updated:
                let message = "Updated \(result.dependency.displayName) at \(result.destinationURL?.path ?? "managed location")."
                appendInstallDiagnostic(level: .info, message: message, suggestedAction: nil)
                diagnosticsService.append(line: message)
            case .skippedAlreadyPresent:
                let message = "Skipped \(result.dependency.displayName); already installed."
                appendInstallDiagnostic(level: .info, message: message, suggestedAction: nil)
                diagnosticsService.append(line: message)
            case .unavailableInBundle:
                let message = "Bundled dependency missing: \(result.dependency.displayName)."
                appendInstallDiagnostic(level: .warning, message: message, suggestedAction: "Reinstall the app build that includes bundled tools.")
                diagnosticsService.append(line: message)
            case .failed(let reason):
                let message = "Failed to install \(result.dependency.displayName): \(reason)"
                appendInstallDiagnostic(level: .error, message: message, suggestedAction: "Open install log and retry.")
                diagnosticsService.append(line: message)
            }
        }

        if action == .updateAll {
            Task { [weak self] in
                guard let self else { return }
                let engineSummary = await self.performOneClickEngineUpdateIfPossible()
                await MainActor.run {
                    self.finalizeManagedDependencyAction(
                        report: report,
                        action: action,
                        actionLabel: actionLabel,
                        diagnosticsService: diagnosticsService,
                        engineSummary: engineSummary
                    )
                }
            }
            return
        }

        finalizeManagedDependencyAction(
            report: report,
            action: action,
            actionLabel: actionLabel,
            diagnosticsService: diagnosticsService,
            engineSummary: nil
        )
    }

    private func performOneClickEngineUpdateIfPossible() async -> String? {
        updateEngineUpdateConfiguration(for: settingsStore.model.engineChannel, resetStatus: false)
        guard engineUpdateConfigured else {
            return "Engine update skipped: not configured for \(settingsStore.model.engineChannel.rawValue)."
        }
        await checkForEngineUpdate()
        guard pendingEngineRelease != nil else {
            return "Engine update check: \(engineUpdateStatus)"
        }
        await applyPendingEngineUpdate()
        return "Engine update: \(engineUpdateStatus)"
    }

    private func finalizeManagedDependencyAction(
        report: ManagedDependencyOperationReport,
        action: DeferredDependencyAction,
        actionLabel: String,
        diagnosticsService: InstallDiagnosticsService,
        engineSummary: String?
    ) {
        if let engineSummary {
            appendInstallDiagnostic(level: .info, message: engineSummary, suggestedAction: nil)
            diagnosticsService.append(line: engineSummary)
        }

        invalidateToolScanCache()
        let scan = currentToolScan(forceRefresh: true)
        let missingRequired = missingRequiredTools(from: scan)
        let missingOptional = missingOptionalTools(from: scan)
        let recommendedMissing = missingYtDlpDependencies()

        let failures = report.failedDependencies
        if !failures.isEmpty {
            let summary = failures
                .map { "\($0.0.displayName): \($0.1)" }
                .joined(separator: "; ")
            installState = .failed(summary)
            appendInstallDiagnostic(level: .error, message: "\(actionLabel.lowercased()) completed with failures: \(summary)", suggestedAction: "Open install log and retry.")
        } else {
            installState = AppViewModel.installCompletionState(missingRequiredTools: missingRequired)
            if missingRequired.isEmpty && missingOptional.isEmpty && recommendedMissing.isEmpty {
                appendInstallDiagnostic(level: .info, message: "\(actionLabel) finished successfully.", suggestedAction: nil)
            } else if missingRequired.isEmpty && missingOptional.isEmpty {
                appendInstallDiagnostic(
                    level: .warning,
                    message: "\(actionLabel) finished. Remaining yt-dlp dependencies: \(recommendedMissing.joined(separator: ", "))",
                    suggestedAction: "Re-run install to provision remaining dependencies from this app build."
                )
            } else if missingRequired.isEmpty {
                appendInstallDiagnostic(
                    level: .warning,
                    message: "\(actionLabel) finished. Additional tools still missing: \(missingOptional.joined(separator: ", "))",
                    suggestedAction: "Re-run install for full feature coverage."
                )
            } else {
                appendInstallDiagnostic(
                    level: .warning,
                    message: "\(actionLabel) finished but missing required tools: \(missingRequired.joined(separator: ", "))",
                    suggestedAction: "Install missing tools before starting downloads."
                )
            }
        }

        diagnosticsService.finishSession()
        installDiagnosticsService = nil

        guard action == .updateAll, let session = updateAllRunSession else { return }
        updateAllRunSession = nil
        updateAllInFlight = false

        let dependenciesSummary = summarizeManagedDependencyReport(report)
        let engineSummaryText = engineSummary ?? "Engine update: \(engineUpdateStatus)"
        let durationSummary = formatDuration(nowProvider().timeIntervalSince(session.startedAt))
        let completedWithFailures = !report.failedDependencies.isEmpty || engineUpdateStatus.localizedCaseInsensitiveContains("failed")

        updateAllStatus = completedWithFailures ? "Update all completed with issues" : "Update all completed"
        updateAllLastSummary = "App: \(session.appSummary) | Dependencies: \(dependenciesSummary) | \(engineSummaryText) | Duration: \(durationSummary)"
    }

    private func summarizeManagedDependencyReport(_ report: ManagedDependencyOperationReport) -> String {
        let installed = report.installedDependencies.count
        let updated = report.updatedDependencies.count
        let skipped = report.skippedDependencies.count
        let unavailable = report.unavailableDependencies.count
        let failed = report.failedDependencies.count
        return "installed \(installed), updated \(updated), skipped \(skipped), unavailable \(unavailable), failed \(failed)"
    }

    private func openTerminalPrefilled(command: String) {
        let managedNote = """
        # Managed dependencies are installed/updated inside the app.
        # Preview:
        # \(command)
        """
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

        writeClipboardText(command)
        let alert = NSAlert()
        alert.messageText = "Preview copied to clipboard"
        alert.informativeText = "Dependency management is in-app. Reference preview:\n\(managedNote)"
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func managedDependencyActionLabel(for action: DeferredDependencyAction) -> String {
        switch action {
        case .installMissing:
            return "Install"
        case .updateAll:
            return "Dependency update"
        }
    }

    private func runDeferredDependencyActionIfNeeded() {
        guard !updateActionsDeferredUntilQueueIdle else { return }
        guard installState != .running else { return }
        if deferredUpdateAllAction {
            deferredUpdateAllAction = false
            runUpdateAll(forceImmediate: true)
            return
        }
        if let action = deferredDependencyAction {
            deferredDependencyAction = nil
            executeManagedDependencyAction(action, forceImmediate: true)
            return
        }
        guard let action = deferredEngineUpdateAction else { return }
        deferredEngineUpdateAction = nil
        switch action {
        case .check:
            Task { await checkForEngineUpdate() }
        case .apply:
            Task { await applyPendingEngineUpdate() }
        }
    }

    func openBrewWebsite() {
        openYtDlpRepositoryWebsite()
    }

    func openYtDlpRepositoryWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp")
    }

    func openYtDlpDependenciesWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp?tab=readme-ov-file#dependencies")
    }

    func openSupportedSitesWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md")
    }

    func openYtDlpExtractorsWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp/wiki/Extractors")
    }

    func openYtDlpFAQWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp/wiki/FAQ")
    }

    func openYtDlpPluginsWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp/wiki/Plugins")
    }

    func openYtDlpEJSWebsite() {
        openExternalURL("https://github.com/yt-dlp/yt-dlp/wiki/EJS")
    }

    var updateActionsDeferredUntilQueueIdle: Bool {
        activeQueueID != nil || queueItems.contains(where: { $0.state == .running || $0.state == .canceling })
    }

    var dependencyCommandInFlight: Bool {
        installState == .running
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

    private func openExternalURL(_ rawValue: String) {
        guard let url = URL(string: rawValue) else { return }
        externalURLOpener(url)
    }

    private func missingYtDlpDependencies() -> [String] {
        let scan = toolLocator.scanYtDlpRecommendedDependencies()
        var missing: [String] = []
        if scan.deno == nil {
            missing.append("deno runtime (preferred)")
        }
        if scan.node == nil {
            missing.append("node runtime (fallback)")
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

        let rawScan = toolLocator.scan()
        let managedURL = engineInstallCoordinator.activeBinaryURL(for: settingsStore.model.engineChannel)
        let ytDlp = (rawScan.ytDlp != nil || !FileManager.default.isExecutableFile(atPath: managedURL.path))
            ? rawScan.ytDlp
            : managedURL
        let scan = (ytDlp: ytDlp, ffmpeg: rawScan.ffmpeg, aria2c: rawScan.aria2c)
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

#if DEBUG
    var toolPathsForTesting: ToolPaths? {
        toolPaths
    }

    func cleanupTemporaryArtifactsForTesting(jobID: UUID) {
        cleanupTemporaryArtifacts(for: jobID)
    }

    func setTestToolScan(_ scan: ToolScan?) {
        if let scan {
            cachedToolScan = (timestamp: Date(), scan: scan)
        } else {
            cachedToolScan = nil
        }
    }
#endif
}
