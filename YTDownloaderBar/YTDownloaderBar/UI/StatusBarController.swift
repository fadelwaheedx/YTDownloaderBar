import AppKit
import SwiftUI
import Combine

final class StatusBarController: NSObject, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let viewModel = AppViewModel()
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
    private var pasteItem: NSMenuItem?
    private var clipboardItem: NSMenuItem?
    private var startStopItem: NSMenuItem?
    private var viewLogItem: NSMenuItem?

    override init() {
        self.panelWindowController = PanelWindowController(viewModel: viewModel)
        super.init()
        configureStatusItem()
        configurePopover()
        configureOnboarding()
        configureUITestOverrides()
    }

    private func configureStatusItem() {
        if let button = statusItem.button {
            button.image = StatusIcon.idle
            button.setAccessibilityLabel("YT Downloader")
            button.setAccessibilityIdentifier("yt-downloader-status-item")
            button.action = #selector(statusItemClicked)
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        observeState()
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

        let pasteItem = NSMenuItem(title: "Paste URL(s) & Download", action: #selector(pasteAndDownload), keyEquivalent: "v")
        pasteItem.target = self
        menu.addItem(pasteItem)
        self.pasteItem = pasteItem

        let clipboardItem = NSMenuItem(title: "Download from Clipboard", action: #selector(downloadFromClipboard), keyEquivalent: "")
        clipboardItem.target = self
        menu.addItem(clipboardItem)
        self.clipboardItem = clipboardItem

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

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openPanel), keyEquivalent: "")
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
        viewModel.runner.$state.sink { [weak self] state in
            guard let self else { return }
            self.statusItem.button?.image = StatusIcon.icon(for: state)
            self.statusItem.button?.toolTip = "YT Downloader - \(state.rawValue.capitalized)"
            self.updateMenuState()
        }.store(in: &cancellables)
    }

    private func configureOnboarding() {
        onboardingWindowController.window?.title = "Get Started"
        if !viewModel.settingsStore.didCompleteOnboarding {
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

    private func configureUITestOverrides() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("--uitest-open-panel") {
            DispatchQueue.main.async { [weak self] in
                self?.openPanel()
            }
        }
    }

    private var cancellables = Set<AnyCancellable>()

    @objc private func statusItemClicked() {
        let event = NSApp.currentEvent
        let isRightClick = event?.type == .rightMouseUp || event?.buttonNumber == 1
        if isRightClick {
            popover.performClose(nil)
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            return
        }
        togglePopover()
    }

    private func togglePopover() {
        guard let button = statusItem.button else { return }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    @objc private func pasteAndDownload() {
        viewModel.startFromPasteURLDialog()
    }

    @objc private func downloadFromClipboard() {
        viewModel.startFromClipboard()
    }

    @objc private func startStop() {
        if viewModel.runner.state == .running {
            viewModel.cancel()
        } else {
            openPanel()
        }
    }

    @objc private func openPanel() {
        panelWindowController.showWindow(nil)
        panelWindowController.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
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

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    private func showOnboarding() {
        if let window = onboardingWindowController.window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateMenuState()
    }

    func menuDidClose(_ menu: NSMenu) {
        if statusItem.menu === menu {
            statusItem.menu = nil
        }
    }

    private func updateMenuState() {
        let isRunning = viewModel.runner.state == .running
        startStopItem?.title = isRunning ? "Stop" : "Start"
        pasteItem?.isEnabled = !isRunning
        clipboardItem?.isEnabled = !isRunning
        viewLogItem?.isEnabled = viewModel.currentJob != nil
    }
}

enum StatusIcon {
    static let idle = NSImage(systemSymbolName: "circle", accessibilityDescription: "Idle")
    static let working = NSImage(systemSymbolName: "arrow.down.circle", accessibilityDescription: "Working")
    static let success = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "Success")
    static let error = NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Error")

    static func icon(for state: JobState) -> NSImage? {
        switch state {
        case .idle: return idle
        case .running: return working
        case .success: return success
        case .error, .canceled: return error
        }
    }
}
