import AppKit
import Foundation
import Combine

@MainActor
final class AppViewModel: ObservableObject {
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
    @Published private(set) var siteCapabilities: SiteCapabilitySnapshot = .unknown
    @Published private(set) var preflightInProgress: Bool = false
    @Published private(set) var largePlaylistConfirmationRequired: Bool = false
    @Published private(set) var strictOverrideStatusMessage: String?
    @Published private(set) var historyEntries: [DownloadHistoryEntry] = []
    @Published private(set) var safetyAuditEvents: [SafetyAuditEvent] = []
    @Published private(set) var showingCompletionDialog = false
    @Published private(set) var completionDialogFileName: String = ""
    @Published private(set) var completionDialogFileSize: String = ""
    @Published private(set) var completionDialogFilePath: String?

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
    private let safetyPolicyEngine: SafetyPolicyEngine
    private let pinService: PINService
    private let safetyAuditStore: SafetyAuditStore?
    private let historyStore: DownloadHistoryStore
    private let supportBundleBuilder: SupportBundleBuilder
    private let logRedactor: LogRedactor

    private var toolPaths: ToolPaths?
    private var installProcess: Process?
    private var installDiagnosticsService: InstallDiagnosticsService?
    private var queuedJobsByID: [UUID: DownloadJob] = [:]
    private let jobStore: DownloadJobStore?
    private var queueScheduler: QueueScheduler?
    private var pendingEngineRelease: EngineReleaseDescriptor?
    private var pendingEngineChannel: EngineChannel?
    private var pendingEngineUpdateCheckUntilIdle = false
    private var pendingEngineUpdateApplyUntilIdle = false
    private var pendingDependencyInstallModeUntilIdle: InstallMode?
    private var pendingDependencyUpdateModeUntilIdle: InstallMode?
    private var activeQueueID: UUID?
    private var preflightTask: Task<Void, Never>?
    private var preflightURLToken: String?
    private var hasConfirmedLargePlaylistStart = false
    private var allowBalancedOverrideForNextStart = false
    private var safetyBlockReasonsByURL: [String: String] = [:]
    private var stopQueueAfterCurrent = false
    private var cancellables = Set<AnyCancellable>()
    private var hasPersistedPostProcessingForActiveJob = false
    private let jobSnapshotStore = DownloadJobSnapshotStore()
    private var persistedJobRecords: [UUID: DownloadJobPersistenceRecord] = [:]
    private var runSnapshotsByJobID: [UUID: DownloadJobRunSnapshot] = [:]
    private var snapshotTimer: Timer?
    private var cachedToolScan: (timestamp: Date, scan: ToolScan)?
    private static let toolScanCacheTTL: TimeInterval = 2
    private typealias ToolScan = (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?)
    private var isUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest")
    }
    private var isUITestProMode: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest-pro-mode")
    }
    private var isUITestStrictSafetyMode: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest-safety-strict")
    }

    private struct DefaultJobStoreResolution {
        let store: DownloadJobStore?
        let errorMessage: String?
    }

    private struct SafetyConfigSnapshot: Equatable {
        let mode: SafetyMode
        let policy: SafetyPolicySettings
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
        safetyPolicyEngine: SafetyPolicyEngine = SafetyPolicyEngine(),
        pinService: PINService? = nil,
        safetyAuditStore: SafetyAuditStore? = nil,
        historyStore: DownloadHistoryStore = DownloadHistoryStore(),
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
        self.preflightService = preflightService
        self.safetyPolicyEngine = safetyPolicyEngine
        self.pinService = pinService ?? PINService(defaults: settingsStore.backingDefaults)
        self.safetyAuditStore = safetyAuditStore ?? SafetyAuditStore()
        self.historyStore = historyStore
        self.supportBundleBuilder = supportBundleBuilder
        self.logRedactor = logRedactor
        if isUITestProMode {
            self.settingsStore.model.appMode = .pro
        }
        if isUITestStrictSafetyMode {
            self.settingsStore.model.safetyMode = .strictAllowlistOnly
        }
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
        restorePersistedSnapshots()
        cleanupTemporaryArtifactsOnLaunch()
        refreshHistory()
        refreshSafetyAuditEvents()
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
        snapshotTimer?.invalidate()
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
        strictOverrideStatusMessage = "Balanced override armed for the next start."
        recordSafetyAudit(
            decision: .warn,
            reasonCode: .none,
            domain: nil,
            extractorKey: siteCapabilities.extractorKey,
            overrideUsed: true,
            note: "Balanced override requested"
        )
    }

    var isStrictPINConfigured: Bool {
        pinService.isConfigured
    }

    var isStrictOverrideActive: Bool {
        pinService.isOverrideActive(now: nowProvider())
    }

    @discardableResult
    func configureStrictPIN(_ pin: String) -> Bool {
        let configured = pinService.setPIN(pin)
        strictOverrideStatusMessage = configured
            ? "Strict PIN configured."
            : "PIN must contain at least 4 digits."
        return configured
    }

    func requestStrictOverride(pin: String) {
        guard settingsStore.model.safetyMode == .strictAllowlistOnly else {
            strictOverrideStatusMessage = "Strict override is only available in Strict mode."
            return
        }
        switch pinService.verify(pin: pin, now: nowProvider()) {
        case .success:
            strictOverrideStatusMessage = "Strict override granted for 10 minutes."
            recordSafetyAudit(
                decision: .warn,
                reasonCode: .none,
                domain: siteCapabilities.domain,
                extractorKey: siteCapabilities.extractorKey,
                overrideUsed: true,
                note: "Strict override granted"
            )
        case .invalid(let remainingAttempts):
            strictOverrideStatusMessage = "Invalid PIN. \(remainingAttempts) attempts remaining."
        case .locked(let remainingSeconds):
            strictOverrideStatusMessage = "PIN locked. Try again in \(formatDuration(remainingSeconds))."
        case .notConfigured:
            strictOverrideStatusMessage = "Set a strict PIN first."
        }
    }

    func addBlockedURLDomainToAllowlist(_ url: String) {
        guard let host = safetyPolicyEngine.normalizedDomain(fromURLString: url) else { return }
        let canonicalHost = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        var policy = settingsStore.model.safetyPolicy
        if policy.allowlistDomains.contains(where: { $0.caseInsensitiveCompare(canonicalHost) == .orderedSame }) {
            strictOverrideStatusMessage = "Domain already in allowlist."
            return
        }
        policy.allowlistDomains.append(canonicalHost)
        settingsStore.model.safetyPolicy = policy
        strictOverrideStatusMessage = "Added \(canonicalHost) to strict allowlist."
        recordSafetyAudit(
            decision: .warn,
            reasonCode: .none,
            domain: canonicalHost,
            extractorKey: siteCapabilities.extractorKey,
            overrideUsed: false,
            note: "Added blocked domain to strict allowlist"
        )
        syncInputAnalysis(raw: latestInputAnalysis.rows.map(\.token).joined(separator: "\n"))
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
        if rawAnalysis.readyLinks.first != preflightURLToken {
            hasConfirmedLargePlaylistStart = false
        }
        triggerPreflightIfNeeded(for: rawAnalysis)
        latestInputAnalysis = applySafetyPolicyPreview(to: rawAnalysis)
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
                let refreshedTokens = self.latestInputAnalysis.rows.map(\.token)
                if !refreshedTokens.isEmpty {
                    let refreshedAnalysis = URLParser.analyze(tokens: refreshedTokens)
                    self.latestInputAnalysis = self.applySafetyPolicyPreview(to: refreshedAnalysis)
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

        let rawAnalysis = URLParser.analyze(tokens: urls)
        triggerPreflightIfNeeded(for: rawAnalysis)
        let policyAnalysis = applySafetyPolicyPreview(to: rawAnalysis)
        latestInputAnalysis = policyAnalysis
        updateLargePlaylistRequirement()
        let strictOverrideActive = settingsStore.model.safetyMode == .strictAllowlistOnly &&
            pinService.isOverrideActive(now: nowProvider())
        let bypassBlocked = settingsStore.model.safetyMode == .off || allowBalancedOverrideForNextStart || strictOverrideActive
        let effectiveBlockedLinks = bypassBlocked ? [] : policyAnalysis.blockedLinks
        let effectiveReadyLinks = bypassBlocked
            ? (rawAnalysis.readyLinks + rawAnalysis.blockedLinks)
            : policyAnalysis.readyLinks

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
                    extractorKey: siteCapabilities.extractorKey,
                    overrideUsed: false,
                    note: "All queued URLs blocked by safety policy: \(blockingOutcome.message)"
                )
                pendingInteractionEvent = .showMissingDependency(
                    message: "All URLs are blocked by current safety policy. Review Safety settings or remove blocked entries."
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
            if !bypassBlocked {
                for blockedURL in effectiveBlockedLinks {
                    let outcome = evaluateSafety(for: blockedURL)
                    recordSafetyAudit(
                        decision: outcome.decision,
                        reasonCode: outcome.reasonCode,
                        domain: safetyPolicyEngine.normalizedDomain(fromURLString: blockedURL),
                        extractorKey: siteCapabilities.extractorKey,
                        overrideUsed: false,
                        note: outcome.message
                    )
                }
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
            let tools = try toolLocator.locate()
            let preferredTools = applyManagedEnginePreference(tools: tools)
            self.toolPaths = preferredTools
            let autoStart = settingsStore.model.jobStartPolicy == .autoAfterValidation
            enqueue(urls: effectiveReadyLinks, tools: preferredTools, autoStart: autoStart)
            if strictOverrideActive {
                strictOverrideStatusMessage = "Strict override in effect."
            } else {
                strictOverrideStatusMessage = nil
            }
            allowBalancedOverrideForNextStart = false
        } catch {
            lastErrorMessage = error.localizedDescription
            lastErrorCategory = .missingTool
            settingsStore.didCompleteOnboarding = false
            pendingInteractionEvent = .openOnboarding
        }
    }

    private func applySafetyPolicyPreview(to analysis: URLInputAnalysis) -> URLInputAnalysis {
        safetyBlockReasonsByURL.removeAll()
        guard settingsStore.model.safetyMode != .off else {
            return analysis
        }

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
        let hasPreflightContext = (url == preflightURLToken && siteCapabilities.confidence != .unknown)
        let extractorKey = hasPreflightContext ? siteCapabilities.extractorKey : nil
        let resolvedDomain = hasPreflightContext ? siteCapabilities.domain : nil
        let title = hasPreflightContext ? siteCapabilities.title : nil
        let description = hasPreflightContext ? siteCapabilities.descriptionText : nil
        let tags = hasPreflightContext ? siteCapabilities.tags : []
        let ageLimit = hasPreflightContext ? siteCapabilities.ageLimit : nil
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
            mode: settingsStore.model.safetyMode,
            policy: settingsStore.model.safetyPolicy,
            context: context
        )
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
        safetyAuditStore.append(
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

    var diagnosticsTabVisible: Bool {
        settingsStore.model.appMode == .pro
    }

    var recentSiteDomains: [String] {
        let domains = historyEntries.compactMap { URLComponents(string: $0.sourceURL)?.host?.lowercased() }
        return Array(Set(domains)).sorted()
    }

    func clearHistory() {
        historyStore.clear()
        refreshHistory()
    }

    func revealHistoryItem(_ entry: DownloadHistoryEntry) {
        if let finalFilePath = entry.finalFilePath, !finalFilePath.isEmpty {
            NSWorkspace.shared.open(URL(fileURLWithPath: finalFilePath))
        } else {
            NSWorkspace.shared.open(URL(fileURLWithPath: entry.outputFolder))
        }
    }

    func redownloadHistoryItem(_ entry: DownloadHistoryEntry) {
        var model = settingsStore.model
        if !entry.outputFolder.isEmpty {
            model.outputFolder = entry.outputFolder
            settingsStore.model = model
        }
        startDownload(urls: [entry.sourceURL])
    }

    func copyHistoryCommand(_ entry: DownloadHistoryEntry) {
        guard let command = entry.commandSummary, !command.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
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
        if activeQueueID == itemID,
           queueItems.contains(where: { $0.id == itemID && ($0.state == .running || $0.state == .canceling) }) {
            runner.cancel()
            activeQueueID = nil
            persistQueueMutation(action: "remove-active-item") {
                try queueScheduler?.markCanceled(jobID: itemID)
            }
            queueItems.removeAll { $0.id == itemID }
            queuedJobsByID[itemID] = nil
            persistedJobRecords[itemID] = nil
            runSnapshotsByJobID[itemID] = nil
            persistAllSnapshots()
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
        persistedJobRecords[itemID] = nil
        runSnapshotsByJobID[itemID] = nil
        persistAllSnapshots()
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
            settingsStore.model.connectionsCount = 4
            settingsStore.model.rateLimit = "2M"
        case .balanced:
            settingsStore.model.mediaType = .videoWithAudio
            settingsStore.model.videoQuality = .max1080
            settingsStore.model.outputRecipe = .defaultVideo
            settingsStore.model.performanceProfile = .balanced
            settingsStore.model.concurrentDownloads = 2
            settingsStore.model.fragments = 8
            settingsStore.model.connectionsCount = 8
            settingsStore.model.rateLimit = nil
        case .bestQuality:
            settingsStore.model.mediaType = .videoWithAudio
            settingsStore.model.videoQuality = .best
            settingsStore.model.outputRecipe = .defaultVideo
            settingsStore.model.performanceProfile = .highThroughput
            settingsStore.model.concurrentDownloads = 3
            settingsStore.model.fragments = 16
            settingsStore.model.connectionsCount = 16
            settingsStore.model.rateLimit = nil
        case .audioOnly:
            settingsStore.model.mediaType = .audioOnly
            settingsStore.model.audioFormat = .mp3
            settingsStore.model.outputRecipe = .defaultAudio
            settingsStore.model.performanceProfile = .balanced
            settingsStore.model.concurrentDownloads = 2
            settingsStore.model.fragments = 8
            settingsStore.model.connectionsCount = 8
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
            return "--format 1080p --profile normal --concurrent-fragments 8 --parallel 2"
        case .bestQuality:
            return "--format best --profile fast-lan --concurrent-fragments 16 --parallel 3"
        case .audioOnly:
            return "--extract-audio --audio-format mp3 --profile normal --parallel 2"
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
        removeQueueItem(itemID)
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
        do {
            let runLogURL = currentJob.map(logFileURL(for:))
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

    func requestOnboarding() {
        NotificationCenter.default.post(name: AppViewModel.openOnboardingNotification, object: nil)
    }

    func checkForAppUpdates() {
        appUpdateStatus = appUpdateService.availabilityDescription
        appUpdateService.checkForUpdates()
    }

    func triggerEngineUpdateCheck() {
        guard !hasActiveDownloadExecution else {
            pendingEngineUpdateCheckUntilIdle = true
            engineUpdateStatus = "Engine update check queued until queue is idle"
            return
        }
        Task { await checkForEngineUpdate() }
    }

    func triggerEngineUpdateApply() {
        guard pendingEngineRelease != nil, pendingEngineChannel != nil else {
            engineUpdateStatus = "No pending engine update"
            return
        }
        guard !hasActiveDownloadExecution else {
            pendingEngineUpdateApplyUntilIdle = true
            engineUpdateStatus = "Engine update install queued until queue is idle"
            return
        }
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

    private func enqueue(urls: [String], tools: ToolPaths, autoStart: Bool) {
        var queuedAny = false
        for url in urls {
            let incomingKey = URLParser.duplicateKey(for: url)
            let alreadyQueued = queueItems.contains {
                URLParser.duplicateKey(for: $0.url) == incomingKey &&
                ($0.state == .queued || $0.state == .running || $0.state == .canceling || $0.state == .paused)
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
            seedPersistenceRecord(for: mutableJob)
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

        settingsStore.$model
            .map { SafetyConfigSnapshot(mode: $0.safetyMode, policy: $0.safetyPolicy) }
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] snapshot in
                guard let self else { return }
                let mode = snapshot.mode
                if mode != .balanced {
                    self.allowBalancedOverrideForNextStart = false
                }
                if mode != .strictAllowlistOnly {
                    self.strictOverrideStatusMessage = nil
                    self.pinService.clearOverride()
                }
                let tokens = self.latestInputAnalysis.rows.map(\.token)
                let refreshed = URLParser.analyze(tokens: tokens)
                self.latestInputAnalysis = self.applySafetyPolicyPreview(to: refreshed)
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
        guard runner.state == .idle || runner.state == .success || runner.state == .error || runner.state == .canceled || runner.state == .paused else {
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
            scheduleSnapshotTimerIfNeeded()
            startNextQueuedJobIfNeeded()
            processQueuedUpdatesIfIdle()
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
            try? queueScheduler?.markCompleted(jobID: id)
            cleanupTemporaryArtifacts(for: id)
            if job.openFolderWhenDone {
                NSWorkspace.shared.open(URL(fileURLWithPath: job.outputFolder))
            }
            DownloadNotificationService.shared.notifySuccess(outputFolder: job.outputFolder, logPath: logURL.path)
            let finalPath = finalFilePathFromLog(logURL)
            if settingsStore.model.showCompletionDialog, let finalPath {
                showCompletionDialog(path: finalPath)
            }
            if let existingRecord = persistedJobRecords[id] {
                var updated = existingRecord
                updated.finalFilePath = finalPath ?? existingRecord.finalFilePath
                updated.expectedFileName = (finalPath ?? existingRecord.finalFilePath).map { URL(fileURLWithPath: $0).lastPathComponent }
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
                try? queueScheduler?.markQueuedIfAvailable(jobID: id)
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
                try? queueScheduler?.markCanceled(jobID: id)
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
                try? queueScheduler?.markQueuedIfAvailable(jobID: id)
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
            try? queueScheduler?.markFailed(jobID: id, message: error.localizedDescription)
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

    func cleanupTemporaryArtifactsForTesting(jobID: UUID) {
        cleanupTemporaryArtifacts(for: jobID)
    }

    private func refreshHistory() {
        historyEntries = historyStore.load()
    }

    private func recordHistoryEntry(
        job: DownloadJob,
        state: DownloadJobLifecycleState,
        errorMessage: String?,
        logURL: URL
    ) {
        let entry = DownloadHistoryEntry(
            id: job.id,
            createdAt: job.createdAt,
            finishedAt: nowProvider(),
            sourceURL: job.urls.first ?? "",
            outputFolder: job.outputFolder,
            finalFilePath: finalFilePathFromLog(logURL),
            lifecycleState: state,
            errorMessage: errorMessage,
            commandSummary: commandSummaryFromLog(logURL),
            durationSeconds: nil,
            fileSizeBytes: nil
        )
        historyStore.append(entry)
        refreshHistory()
    }

    private func finalFilePathFromLog(_ logURL: URL) -> String? {
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        let marker = "after_move:FILE="
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
            let value = String(line)
            guard value.hasPrefix(marker) else { continue }
            let path = String(value.dropFirst(marker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return path.isEmpty ? nil : path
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
        supportLogRedactor.redact(input)
    }

    private func sanitizeSensitiveText(_ input: String) -> String {
        logRedactor.redact(input)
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
        let speedBps = progressSnapshot?.speedBps ?? record.lastProgress?.speedBps ?? 0
        let etaSec = progressSnapshot?.etaSec ?? record.lastProgress?.etaSec
        let fileName = record.expectedFileName ??
            record.finalFilePath.map { URL(fileURLWithPath: $0).lastPathComponent } ??
            URL(string: queueItem.url)?.lastPathComponent.nonEmpty ??
            "download-\(itemID.uuidString.prefix(8))"
        let stateText = queueStateTitle(queueItem.state)
        let resumable = isJobResumable(jobID: itemID)
        let connectionsCount = max(1, record.connectionsCount)
        let segments = segmentLevels(for: effectivePercent, state: queueItem.state, connectionsCount: connectionsCount)
        let rows = connectionRows(for: queueItem.state, connectionsCount: connectionsCount, percent: effectivePercent)
        let pauseOrResumeLabel: String = queueItem.state == .paused ? "Resume" : "Pause"

        return DownloadDetailsViewModel(
            jobID: itemID,
            title: detailsWindowTitle(state: queueItem.state, percent: effectivePercent, fileName: fileName),
            status: stateText,
            percent: effectivePercent,
            downloadedBytes: downloadedBytes,
            totalBytes: totalBytes,
            speedBps: speedBps,
            etaSec: etaSec,
            fileSizeDisplay: readableByteCount(totalBytes),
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
        let normalizedConnections = max(1, min(connectionsCount, 32))
        record.connectionsCount = normalizedConnections
        record.rememberOnResume = rememberOnResume
        persistedJobRecords[jobID] = record

        if var job = queuedJobsByID[jobID] {
            job.fragments = normalizedConnections
            job.aria2cConnections = min(16, normalizedConnections)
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
        if record.url == preflightURLToken, siteCapabilities.isLive {
            return false
        }
        let discovered = discoverPartialPaths(jobID: jobID)
        let hasExistingPartial = (record.partialPaths + discovered)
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

    private func persistAllSnapshots() {
        let records = persistedJobRecords.values
            .sorted(by: { $0.createdAt < $1.createdAt })
        do {
            try jobSnapshotStore.save(records)
        } catch {
            lastErrorMessage = "Job snapshot persistence failed: \(error.localizedDescription)"
            lastErrorCategory = .disk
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
        processQueuedUpdatesIfIdle()
    }

    private var hasActiveDownloadExecution: Bool {
        activeQueueID != nil || queueItems.contains(where: { $0.state == .running || $0.state == .canceling })
    }

    private func processQueuedUpdatesIfIdle() {
        guard !hasActiveDownloadExecution else { return }

        let shouldCheckEngine = pendingEngineUpdateCheckUntilIdle
        let shouldApplyEngine = pendingEngineUpdateApplyUntilIdle
        let installMode = pendingDependencyInstallModeUntilIdle
        let updateMode = pendingDependencyUpdateModeUntilIdle

        pendingEngineUpdateCheckUntilIdle = false
        pendingEngineUpdateApplyUntilIdle = false
        pendingDependencyInstallModeUntilIdle = nil
        pendingDependencyUpdateModeUntilIdle = nil

        if shouldCheckEngine {
            triggerEngineUpdateCheck()
        }
        if shouldApplyEngine {
            triggerEngineUpdateApply()
        }
        if let installMode {
            installDependencies(mode: installMode)
        }
        if let updateMode {
            updateDependencies(mode: updateMode)
        }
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
        let fields = payload.split(separator: ":")
        var values: [String: String] = [:]
        for field in fields {
            guard let separator = field.firstIndex(of: "=") else { continue }
            let key = String(field[..<separator])
            let value = String(field[field.index(after: separator)...])
            values[key] = value
        }
        let percentString = (values["pc"] ?? "").replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
        let percent = Double(percentString) ?? fallback?.percent ?? 0
        let downloaded = Int64(values["dl"] ?? "") ?? fallback?.downloadedBytes ?? 0
        let total = Int64(values["tot"] ?? "") ?? fallback?.totalBytes ?? 0
        let speed = Int64(values["spd"] ?? "") ?? fallback?.speedBps ?? 0
        let eta = Int(values["eta"] ?? "") ?? fallback?.etaSec
        return DownloadJobProgressSnapshot(
            percent: percent,
            downloadedBytes: downloaded,
            totalBytes: total,
            speedBps: speed,
            etaSec: eta,
            updatedAt: nowProvider()
        )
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

        return DownloadJobPersistenceRecord(
            id: job.id,
            createdAt: job.createdAt,
            url: job.urls.first ?? "",
            title: current?.title ?? (job.urls.first == preflightURLToken ? siteCapabilities.title : nil),
            extractorKey: current?.extractorKey ?? (job.urls.first == preflightURLToken ? siteCapabilities.extractorKey : nil),
            domain: current?.domain ?? (job.urls.first == preflightURLToken ? siteCapabilities.domain : nil),
            status: queueItem?.state.rawValue ?? current?.status ?? QueueItemState.queued.rawValue,
            lastError: queueItem?.lastErrorMessage ?? current?.lastError,
            playlistMode: job.playlistMode,
            rangeFrom: job.playlistStart,
            rangeTo: job.playlistEnd,
            outputFolder: job.outputFolder,
            outputTemplate: job.outputTemplate,
            finalFilePath: current?.finalFilePath,
            expectedFileName: expectedFileName,
            overwritePolicy: job.outputConflictPolicy,
            safeFilenames: true,
            resumeEnabled: true,
            presetName: selectedPreset.rawValue,
            formatSelector: job.mediaType == .audioOnly ? "ba[ext=m4a]/ba" : nil,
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

    private func discoverPartialPaths(jobID: UUID) -> [String] {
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
        if let outputFolder = queueItems.first(where: { $0.id == jobID })?.outputFolder,
           let files = try? FileManager.default.contentsOfDirectory(atPath: outputFolder) {
            for name in files where name.lowercased().contains(".part") {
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
        let port = (job.proxyPort ?? 0) > 0 ? ":\(job.proxyPort!)" : ""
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

    func save(_ records: [DownloadJobPersistenceRecord]) throws {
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
        if hasActiveDownloadExecution {
            pendingDependencyInstallModeUntilIdle = mode
            installLastLine = "Dependency install queued until queue is idle"
            appendInstallDiagnostic(level: .info, message: installLastLine, suggestedAction: nil)
            return
        }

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
        if hasActiveDownloadExecution {
            pendingDependencyUpdateModeUntilIdle = mode
            installLastLine = "Dependency update queued until queue is idle"
            appendInstallDiagnostic(level: .info, message: installLastLine, suggestedAction: nil)
            return
        }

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
        var brewPackages: [String] = []
        for toolName in missingInstallableTools() {
            let packageName = brewPackageName(for: toolName)
            if !brewPackages.contains(packageName) {
                brewPackages.append(packageName)
            }
        }
        let dependencyScan = toolLocator.scanYtDlpRecommendedDependencies()

        let needsYtDlpEjs = dependencyScan.ytDlpEjs == nil
        let needsNodeRuntime = dependencyScan.node == nil
        if (needsYtDlpEjs || needsNodeRuntime) && !brewPackages.contains("node") {
            brewPackages.append("node")
        }

        return DependencyInstallPlan(
            brewPackages: brewPackages,
            installYtDlpEjs: needsYtDlpEjs
        )
    }

    private func brewPackageName(for toolName: String) -> String {
        switch toolName {
        case "aria2c":
            return "aria2"
        default:
            return toolName
        }
    }

    private func dependencyUpdatePlan() -> DependencyUpdatePlan {
        let brewPackages: [String] = ["yt-dlp", "ffmpeg", "aria2", "node"]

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
                commands.append("\(npmPath) install --global yt-dlp-ejs@latest")
            } else {
                commands.append("/opt/homebrew/bin/npm install --global yt-dlp-ejs@latest || /usr/local/bin/npm install --global yt-dlp-ejs@latest || npm install --global yt-dlp-ejs@latest")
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
                commands.append("\(npmPath) install --global --force yt-dlp-ejs@latest")
            } else {
                commands.append("/opt/homebrew/bin/npm install --global --force yt-dlp-ejs@latest || /usr/local/bin/npm install --global --force yt-dlp-ejs@latest || npm install --global --force yt-dlp-ejs@latest")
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
        if scan.node == nil {
            missing.append("node runtime")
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
