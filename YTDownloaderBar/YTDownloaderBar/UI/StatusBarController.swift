import AppKit
import SwiftUI
import Combine

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    static var forceDisableStatusItemForTesting = false

    private let processArguments: [String]
    private let statusItemEnabled: Bool
    private lazy var statusItem: NSStatusItem? = {
        guard statusItemEnabled else { return nil }
        return NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }()
    private let popover = NSPopover()
    private let viewModel: AppViewModel
    private let shouldUpdateStatusButton: Bool
    private let interactionPresenter = AppInteractionPresenter()
    private let panelWindowController: PanelWindowController
    private lazy var onboardingWindowController: OnboardingWindowController = {
        OnboardingWindowController(
            viewModel: viewModel,
            onComplete: { [weak self] in
                self?.viewModel.settingsStore.didCompleteOnboarding = true
                self?.onboardingWindowController.close()
            },
            onOpenPanel: { [weak self] in
                self?.openPanel()
            }
        )
    }()
    private lazy var menu: NSMenu = buildMenu()
    private var statusSummaryItem: NSMenuItem?
    private var pasteItem: NSMenuItem?
    private var clipboardItem: NSMenuItem?
    private var clipboardMonitoringItem: NSMenuItem?
    private var recoveryItem: NSMenuItem?
    private var startStopItem: NSMenuItem?
    private var viewLogItem: NSMenuItem?
    private var statusRefreshScheduled = false
    private var clipboardMonitorTimer: Timer?
    private var lastPasteboardChangeCount: Int = NSPasteboard.general.changeCount
    private var clipboardDedupeState = ClipboardDedupeState()

    deinit {
        clipboardMonitorTimer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        AppCommandBus.shared.startDownloadFromClipboard = nil
        AppCommandBus.shared.openPanel = nil
        AppCommandBus.shared.installMissingTools = nil
        AppCommandBus.shared.runUpdateAll = nil
        AppCommandBus.shared.startDownloadWithURL = nil
        AppCommandBus.shared.runRecoveryAction = nil
        AppCommandBus.shared.readMenuBarStatus = nil
        AppCommandBus.shared.copyDebugInfo = nil
        AppCommandBus.shared.applyLocalRecommendation = nil
        AppCommandBus.shared.readLocalRecommendation = nil
    }

    init(
        viewModel: AppViewModel,
        processArgumentsProvider: () -> [String] = { ProcessInfo.processInfo.arguments }
    ) {
        self.viewModel = viewModel
        self.processArguments = processArgumentsProvider()
        // Disable status item in unit test host to avoid side effects and crashes in headless environments.
        let isUITest = processArguments.contains("--uitest")
        var isUnitTest = (ProcessInfo.processInfo.processName.localizedCaseInsensitiveContains("xctest") ||
                         NSClassFromString("XCTest") != nil ||
                         ProcessInfo.processInfo.environment.keys.contains("XCTestConfigurationFilePath")) && !isUITest

        if Self.forceDisableStatusItemForTesting {
            isUnitTest = true
        }

        self.statusItemEnabled = !isUnitTest
        self.shouldUpdateStatusButton = self.statusItemEnabled
        self.panelWindowController = PanelWindowController(viewModel: viewModel)
        super.init()
        configureStatusItem()
        configurePopover()
        configureOnboarding()
        configureCommandBus()
    }

    convenience override init() {
        self.init(viewModel: AppViewModel(appUpdateService: AppUpdateService(startingUpdater: true)))
    }

    private func configureStatusItem() {
        if let button = statusItem?.button {
            button.image = StatusIcon.idle
            button.title = " Idle"
            button.imagePosition = .imageLeading
            button.setAccessibilityLabel(statusItemAccessibilityLabel(detailText: viewModel.menuBarGlanceState.detailText))
            button.setAccessibilityIdentifier("yt-downloader-status-item")
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        observeState()
        updateStatusPresentation()
        updateMenuState()
        LaunchPerformanceTracker.shared.markStatusBarReady()
    }

    private func configurePopover() {
        let contentView = PopoverView(
            viewModel: viewModel,
            onOpenPanel: { [weak self] in
                self?.openPanel()
            }
        )
        popover.contentViewController = NSHostingController(rootView: contentView)
        popover.behavior = .transient
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let statusSummary = NSMenuItem(title: "Status: Idle", action: nil, keyEquivalent: "")
        statusSummary.isEnabled = false
        menu.addItem(statusSummary)
        self.statusSummaryItem = statusSummary

        menu.addItem(.separator())

        let pasteItem = NSMenuItem(title: "Paste URL(s) & Download", action: #selector(pasteAndDownload), keyEquivalent: "v")
        pasteItem.target = self
        menu.addItem(pasteItem)
        self.pasteItem = pasteItem

        let clipboardItem = NSMenuItem(title: "Download from Clipboard", action: #selector(downloadFromClipboard), keyEquivalent: "")
        clipboardItem.target = self
        menu.addItem(clipboardItem)
        self.clipboardItem = clipboardItem

        let clipboardMonitoringTitle = viewModel.settingsStore.model.clipboardMonitor.enabled
            ? "Clipboard Monitoring: On"
            : "Clipboard Monitoring: Off"
        let clipboardMonitoringItem = NSMenuItem(title: clipboardMonitoringTitle, action: #selector(toggleClipboardMonitoring), keyEquivalent: "")
        clipboardMonitoringItem.target = self
        menu.addItem(clipboardMonitoringItem)
        self.clipboardMonitoringItem = clipboardMonitoringItem

        let recoveryItem = NSMenuItem(title: "Recovery", action: #selector(runRecovery), keyEquivalent: "")
        recoveryItem.target = self
        menu.addItem(recoveryItem)
        self.recoveryItem = recoveryItem

        menu.addItem(.separator())

        let startStop = NSMenuItem(title: "Start/Stop", action: #selector(startStop), keyEquivalent: "")
        startStop.target = self
        menu.addItem(startStop)
        self.startStopItem = startStop

        let openPanelItem = NSMenuItem(title: "Open Panel…", action: #selector(openPanel), keyEquivalent: ",")
        openPanelItem.target = self
        menu.addItem(openPanelItem)

        menu.addItem(.separator())

        let openDownloads = NSMenuItem(title: "Open Downloads", action: #selector(openDownloads), keyEquivalent: "")
        openDownloads.target = self
        menu.addItem(openDownloads)

        let viewLog = NSMenuItem(title: "View Log", action: #selector(viewLog), keyEquivalent: "")
        viewLog.target = self
        menu.addItem(viewLog)
        self.viewLogItem = viewLog

        let viewInstallLog = NSMenuItem(title: "View Install Log", action: #selector(viewInstallLog), keyEquivalent: "")
        viewInstallLog.target = self
        menu.addItem(viewInstallLog)

        let updateDependencies = NSMenuItem(title: "Update All (App + Engine + Dependencies)", action: #selector(updateAll), keyEquivalent: "")
        updateDependencies.target = self
        menu.addItem(updateDependencies)

        let copyDebugInfo = NSMenuItem(title: "Copy Debug Info", action: #selector(copyDebugInfo), keyEquivalent: "")
        copyDebugInfo.target = self
        menu.addItem(copyDebugInfo)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let onboardingItem = NSMenuItem(title: "Onboarding…", action: #selector(openOnboarding), keyEquivalent: "")
        onboardingItem.target = self
        menu.addItem(onboardingItem)

        let quitItem = NSMenuItem(title: "Quit YT Downloader", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    private func observeState() {
        viewModel.runner.$state.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$isQueueRunning.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.runner.$progressPercent.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.runner.$activityPhase.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$queueItems.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$lastErrorCategory.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$lastErrorMessage.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$latestInputAnalysis.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$historyEntries.sink { [weak self] _ in
            self?.scheduleStatusRefresh()
        }.store(in: &cancellables)
        viewModel.$pendingInteractionEvent.compactMap { $0 }.sink { [weak self] event in
            self?.handleInteractionEvent(event)
        }.store(in: &cancellables)
        viewModel.settingsStore.$model.sink { [weak self] model in
            guard let self else { return }
            self.viewModel.shortcutService.configureGlobalShortcuts(
                openMenuShortcut: model.keyboardShortcutOpenMenu,
                pasteTrimmedShortcut: model.keyboardShortcutPasteTrimmed,
                onOpenMenu: { [weak self] in self?.openPanelFromShortcut() },
                onPasteTrimmed: { [weak self] in self?.viewModel.startFromClipboard() }
            )
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.refreshClipboardMonitoring()
                self.scheduleStatusRefresh()
            }
        }.store(in: &cancellables)
        refreshClipboardMonitoring()
    }

    private func refreshStatusSurfaces() {
        updateStatusPresentation()
        updateMenuState()
    }

    private func scheduleStatusRefresh() {
        guard !statusRefreshScheduled else { return }
        statusRefreshScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.statusRefreshScheduled = false
            self.refreshStatusSurfaces()
        }
    }

    private func configureOnboarding() {
        onboardingWindowController.window?.title = "Get Started"
        let shouldOpenPanelForUITest = processArguments.contains("--uitest-open-panel")
        let shouldOpenPopoverForUITest = processArguments.contains("--uitest-open-popover")

        if shouldOpenPanelForUITest || shouldOpenPopoverForUITest {
            viewModel.settingsStore.didCompleteOnboarding = true
        }

        if shouldOpenPanelForUITest {
            DispatchQueue.main.async { [weak self] in
                self?.openPanel()
            }
        } else if shouldOpenPopoverForUITest {
            DispatchQueue.main.async { [weak self] in
                self?.openPopoverForUITesting()
            }
        } else if !viewModel.settingsStore.didCompleteOnboarding {
            DispatchQueue.main.async { [weak self] in
                self?.showOnboarding()
            }
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(openOnboarding),
            name: AppViewModel.openOnboardingNotification,
            object: nil
        )
    }

    private func configureCommandBus() {
        AppCommandBus.shared.startDownloadFromClipboard = { [weak self] in
            DispatchQueue.main.async {
                self?.viewModel.startFromClipboard()
            }
        }
        AppCommandBus.shared.openPanel = { [weak self] in
            DispatchQueue.main.async {
                self?.openPanel()
            }
        }
        AppCommandBus.shared.installMissingTools = { [weak self] in
            DispatchQueue.main.async {
                self?.viewModel.installDependencies(mode: .missingOnly)
            }
        }
        AppCommandBus.shared.runUpdateAll = { [weak self] in
            DispatchQueue.main.async {
                self?.viewModel.runUpdateAll()
            }
        }
        AppCommandBus.shared.startDownloadWithURL = { [weak self] url in
            DispatchQueue.main.async {
                self?.viewModel.startDownload(urls: [url], source: .appIntent)
            }
        }
        AppCommandBus.shared.runRecoveryAction = { [weak self] in
            guard let self else { return false }
            if Thread.isMainThread {
                return self.viewModel.performMenuBarRecoveryAction(openPanel: { [weak self] in
                    self?.openPanel()
                })
            }
            var handled = false
            DispatchQueue.main.sync {
                handled = self.viewModel.performMenuBarRecoveryAction(openPanel: { [weak self] in
                    self?.openPanel()
                })
            }
            return handled
        }
        AppCommandBus.shared.readMenuBarStatus = { [weak self] in
            guard let self else { return "Unavailable" }
            if Thread.isMainThread {
                return self.viewModel.menuBarGlanceState.detailText
            }
            var statusText = "Unavailable"
            DispatchQueue.main.sync {
                statusText = self.viewModel.menuBarGlanceState.detailText
            }
            return statusText
        }
        AppCommandBus.shared.copyDebugInfo = { [weak self] in
            DispatchQueue.main.async {
                self?.viewModel.copyDebugInfoToClipboard()
            }
        }
        AppCommandBus.shared.applyLocalRecommendation = { [weak self] in
            guard let self else { return false }
            if Thread.isMainThread {
                return self.viewModel.applyLocalRecommendation()
            }
            var applied = false
            DispatchQueue.main.sync {
                applied = self.viewModel.applyLocalRecommendation()
            }
            return applied
        }
        AppCommandBus.shared.readLocalRecommendation = { [weak self] in
            guard let self else { return "No local recommendation available." }
            if Thread.isMainThread {
                return self.viewModel.localRecommendationSummary
            }
            var summary = "No local recommendation available."
            DispatchQueue.main.sync {
                summary = self.viewModel.localRecommendationSummary
            }
            return summary
        }
    }

    private var cancellables = Set<AnyCancellable>()

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || event?.buttonNumber == 1
        if isRightClick {
            popover.performClose(nil)
            statusItem?.menu = menu
            statusItem?.button?.performClick(nil)
            return
        }
        togglePopover()
    }

    private func togglePopover() {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func openPopoverForUITesting(maxAttempts: Int = 12) {
        guard processArguments.contains("--uitest-open-popover") else { return }

        func attempt(_ remaining: Int) {
            guard remaining > 0 else { return }
            guard let button = statusItem?.button else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    attempt(remaining - 1)
                }
                return
            }
            if !popover.isShown {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            }
            if !popover.isShown {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                    attempt(remaining - 1)
                }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            attempt(maxAttempts)
        }
    }

    private func openPanelFromShortcut() {
        if panelWindowController.window?.isVisible == true {
            presentWindow(panelWindowController.window)
            return
        }
        openPanel()
    }

    @objc private func pasteAndDownload() {
        viewModel.startFromPasteURLDialog()
    }

    @objc private func downloadFromClipboard() {
        viewModel.startFromClipboard()
    }

    @objc private func toggleClipboardMonitoring() {
        var next = viewModel.settingsStore.model.clipboardMonitor
        next.enabled.toggle()
        viewModel.settingsStore.model.clipboardMonitor = next
    }

    @objc private func startStop() {
        if viewModel.runner.state == .running || viewModel.runner.state == .canceling {
            viewModel.cancel()
        } else {
            openPanel()
        }
    }

    @objc private func runRecovery() {
        _ = viewModel.performMenuBarRecoveryAction(openPanel: { [weak self] in
            self?.openPanel()
        })
    }

    @objc private func openPanel() {
        viewModel.refreshInstallerToolScan()
        panelWindowController.showWindow(nil)
        presentWindow(panelWindowController.window)
    }

    @objc private func openSettings() {
        openPanel()
    }

    @objc private func openOnboarding() {
        showOnboarding()
    }

    @objc private func openDownloads() {
        let path = viewModel.settingsStore.model.outputFolder
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    @objc private func viewLog() {
        viewModel.viewLog()
    }

    @objc private func viewInstallLog() {
        viewModel.viewInstallLog()
    }

    @objc private func updateAll() {
        viewModel.runUpdateAll()
    }

    @objc private func copyDebugInfo() {
        viewModel.copyDebugInfoToClipboard()
    }

    @objc private func quit() {
        viewModel.shortcutService.clearGlobalShortcuts()
        NSApp.terminate(nil)
    }

    private func showOnboarding() {
        viewModel.refreshInstallerToolScan()
        presentWindow(onboardingWindowController.window)
    }

    private func presentWindow(_ window: NSWindow?) {
        guard let window else { return }
        normalizeWindowPosition(window)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func normalizeWindowPosition(_ window: NSWindow) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visibleFrame = screen.visibleFrame
        var frame = window.frame
        let isOutsideVisible =
            frame.maxX < visibleFrame.minX ||
            frame.minX > visibleFrame.maxX ||
            frame.maxY < visibleFrame.minY ||
            frame.minY > visibleFrame.maxY
        let overflowsVisible =
            frame.minX < visibleFrame.minX ||
            frame.maxX > visibleFrame.maxX ||
            frame.minY < visibleFrame.minY ||
            frame.maxY > visibleFrame.maxY
        guard isOutsideVisible || overflowsVisible else { return }
        frame.origin.x = visibleFrame.midX - (frame.width / 2)
        frame.origin.y = visibleFrame.midY - (frame.height / 2)
        window.setFrame(frame, display: true)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenuState()
    }

    func menuDidClose(_ menu: NSMenu) {
        if statusItem?.menu === menu {
            statusItem?.menu = nil
        }
    }

    private func updateMenuState() {
        let isRunning = viewModel.runner.state == .running || viewModel.runner.state == .canceling || viewModel.isQueueRunning
        let glance = viewModel.menuBarGlanceState
        startStopItem?.title = isRunning ? "Stop" : "Start"
        pasteItem?.isEnabled = !isRunning
        clipboardItem?.isEnabled = !isRunning
        clipboardMonitoringItem?.title = viewModel.settingsStore.model.clipboardMonitor.enabled ? "Clipboard Monitoring: On" : "Clipboard Monitoring: Off"
        viewLogItem?.isEnabled = viewModel.hasRunLogAvailable
        recoveryItem?.title = glance.recoveryTitle ?? "Recovery Unavailable"
        recoveryItem?.isEnabled = glance.recoveryTitle != nil
        statusSummaryItem?.title = "Status: \(glance.detailText)"
    }

    private func updateStatusPresentation() {
        guard shouldUpdateStatusButton else { return }
        guard let button = statusItem?.button else { return }
        let glance = viewModel.menuBarGlanceState
        button.image = StatusIcon.icon(for: glance.phase)
        button.title = " \(glance.shortText)"
        button.toolTip = "YT Downloader - \(glance.detailText)"
        button.setAccessibilityLabel(statusItemAccessibilityLabel(detailText: glance.detailText))
    }

    private func statusItemAccessibilityLabel(detailText: String) -> String {
        "YT Downloader. \(detailText)"
    }

    private func handleInteractionEvent(_ event: AppInteractionEvent) {
        if case .confirmInvalidURLs = event {
            presentInvalidURLDecisionAlert()
            viewModel.pendingInteractionEvent = nil
            return
        }

        interactionPresenter.handle(
            event,
            openOnboarding: { [weak self] in
                self?.openOnboarding()
            },
            openURL: { url in
                NSWorkspace.shared.open(url)
            },
            showAlert: { [weak self] message in
                self?.presentInteractionAlert(message: message)
            }
        )
        viewModel.pendingInteractionEvent = nil
    }

    private func presentInteractionAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = "Action Required"
        alert.informativeText = message
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func presentInvalidURLDecisionAlert() {
        let analysis = viewModel.latestInputAnalysis
        guard !analysis.readyLinks.isEmpty else { return }

        let alert = NSAlert()
        if !analysis.invalidLinks.isEmpty && !analysis.blockedLinks.isEmpty {
            alert.messageText = "Some URLs cannot be used"
            alert.informativeText = "Invalid and blocked URLs will be ignored. Continue with allowed URLs only?"
        } else if !analysis.invalidLinks.isEmpty {
            alert.messageText = "Some URLs look invalid"
            alert.informativeText = "Invalid tokens will be ignored. Continue with valid URLs only?"
        } else {
            alert.messageText = "Some URLs are blocked"
            alert.informativeText = "Blocked URLs (policy) will be ignored. Continue with allowed URLs only?"
        }
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Re-enter")
        if alert.runModal() == .alertFirstButtonReturn {
            viewModel.startDownload(urls: analysis.readyLinks)
        }
    }

    private func refreshClipboardMonitoring() {
        clipboardMonitorTimer?.invalidate()
        clipboardMonitorTimer = nil
        clipboardDedupeState.reset()
        lastPasteboardChangeCount = NSPasteboard.general.changeCount
        guard statusItemEnabled else { return }
        guard viewModel.settingsStore.model.clipboardMonitor.enabled else { return }

        clipboardMonitorTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollClipboard()
            }
        }
        if let timer = clipboardMonitorTimer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    private func pollClipboard() {
        let monitor = viewModel.settingsStore.model.clipboardMonitor
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastPasteboardChangeCount else { return }
        lastPasteboardChangeCount = pasteboard.changeCount

        let raw = pasteboard.string(forType: .string) ?? ""
        let tokens = URLParser.split(raw: raw)
        guard !tokens.isEmpty else { return }

        let analysis = URLParser.analyze(tokens: tokens)
        guard !analysis.readyLinks.isEmpty else { return }
        let allowedURLs = analysis.readyLinks.filter { isClipboardURLAllowed($0, monitor: monitor) }
        guard !allowedURLs.isEmpty else { return }

        let hashInput = allowedURLs
            .map { URLParser.canonicalURLKey(for: $0) }
            .sorted()
            .joined(separator: "|")
        let hash = SHA256Hasher.hexDigest(data: Data(hashInput.utf8))
        let dedupeWindow = TimeInterval(max(1, monitor.dedupeWindowSeconds))
        if clipboardDedupeState.shouldSkip(hash: hash, now: Date(), window: dedupeWindow) {
            return
        }
        viewModel.startDownload(urls: allowedURLs, source: .clipboardMonitor)
    }

    private func isClipboardURLAllowed(_ urlString: String, monitor: ClipboardMonitorSettings) -> Bool {
        guard let host = URLComponents(string: urlString)?.host?.lowercased() else {
            return false
        }
        let denied = monitor.denylist.map { $0.lowercased() }
        if denied.contains(where: { host == $0 || host.hasSuffix(".\($0)") }) {
            return false
        }
        let allowed = monitor.allowlist.map { $0.lowercased() }
        if allowed.isEmpty {
            return true
        }
        return allowed.contains(where: { host == $0 || host.hasSuffix(".\($0)") })
    }

#if DEBUG
    var clipboardMonitoringMenuTitleForTesting: String? {
        _ = menu
        return clipboardMonitoringItem?.title
    }

    var isStatusItemEnabledForTesting: Bool {
        statusItemEnabled
    }

    var isClipboardMonitoringActiveForTesting: Bool {
        clipboardMonitorTimer != nil
    }

    var statusItemAccessibilityLabelForTesting: String {
        if let button = statusItem?.button,
           let label = button.accessibilityLabel(), !label.isEmpty {
            return label
        }
        return statusItemAccessibilityLabel(detailText: viewModel.menuBarGlanceState.detailText)
    }

    var menuItemActionByTitleForTesting: [String: String] {
        _ = menu
        var mapping: [String: String] = [:]
        for item in menu.items {
            guard !item.title.isEmpty, let action = item.action else { continue }
            mapping[item.title] = NSStringFromSelector(action)
        }
        return mapping
    }

    var isPanelWindowVisibleForTesting: Bool {
        panelWindowController.window?.isVisible == true
    }
#endif
}

struct ClipboardDedupeState {
    private(set) var lastHash: String?
    private(set) var lastObservedAt: Date = .distantPast

    mutating func shouldSkip(hash: String, now: Date, window: TimeInterval) -> Bool {
        if hash == lastHash && now.timeIntervalSince(lastObservedAt) < window {
            return true
        }
        lastHash = hash
        lastObservedAt = now
        return false
    }

    mutating func reset() {
        lastHash = nil
        lastObservedAt = .distantPast
    }
}

enum StatusIcon {
    static let idle = NSImage(systemSymbolName: "circle", accessibilityDescription: "Idle")
    static let working = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Downloading")
    static let blocked = NSImage(systemSymbolName: "hand.raised.circle", accessibilityDescription: "Blocked")
    static let attention = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Needs Attention")

    static func icon(for phase: MenuBarGlanceState.Phase) -> NSImage? {
        switch phase {
        case .idle:
            return idle
        case .downloading:
            return working
        case .blocked:
            return blocked
        case .needsAttention:
            return attention
        }
    }
}
