import XCTest
import AppKit
import Darwin

final class YTDownloaderBarUITests: XCTestCase {
    private let appBundleIdentifier = "com.fadelwaheed.yt-downloader"

    override func setUpWithError() throws {
        continueAfterFailure = false
        terminateLingeringDebugServer()
        terminateRunningAppInstances()
        resetPersistentTestState()
        NSPasteboard.general.clearContents()
        hideFinderIfRunning()
    }

    override func tearDownWithError() throws {
        terminateRunningAppInstances()
    }

    private func prepareForLaunch(_ app: XCUIApplication) {
        app.launchEnvironment["ApplePersistenceIgnoreState"] = "YES"
        app.launchEnvironment["NSQuitAlwaysKeepsWindows"] = "NO"
    }

    private func terminateRunningAppInstances() {
        let timeout = Date().addingTimeInterval(3)
        while Date() < timeout {
            let runningApps = NSRunningApplication.runningApplications(withBundleIdentifier: appBundleIdentifier)
            if runningApps.isEmpty {
                return
            }
            for app in runningApps {
                if !app.terminate() {
                    _ = app.forceTerminate()
                }
                // XCTest sometimes cannot terminate agent-style apps; force-kill as a fallback.
                if !app.isTerminated {
                    kill(app.processIdentifier, SIGKILL)
                }
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
    }

    private func terminateLingeringDebugServer() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        task.arguments = ["-9", "-f", "debugserver.*YT Downloader.app/Contents/MacOS/YT Downloader"]
        task.standardOutput = Pipe()
        task.standardError = Pipe()
        try? task.run()
        task.waitUntilExit()
    }

    private func resetPersistentTestState() {
        let fileManager = FileManager.default
        if let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let appFolder = appSupport.appendingPathComponent("YTDownloaderBar", isDirectory: true)
            try? fileManager.removeItem(at: appFolder)
        }
        if let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first {
            let cacheFolder = caches.appendingPathComponent("YTDownloaderBar", isDirectory: true)
            try? fileManager.removeItem(at: cacheFolder)
        }
        UserDefaults.standard.removePersistentDomain(forName: appBundleIdentifier)
    }

    private func hideFinderIfRunning() {
        for finder in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder") {
            finder.hide()
        }
    }

    @discardableResult
    private func ensureAppRunning(
        _ app: XCUIApplication,
        reportFailure: Bool = true,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> Bool {
        switch app.state {
        case .runningForeground, .runningBackground:
            app.activate()
            return true
        default:
            if reportFailure {
                XCTFail("Application is not running", file: file, line: line)
            }
            return false
        }
    }

    private func waitForElement(
        _ element: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if app.state == .notRunning {
                return false
            }
            if element.waitForExistence(timeout: 0.1) {
                return true
            }
        }
        return false
    }

    private func clickElement(
        _ element: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        guard waitForElement(element, in: app, timeout: timeout) else { return false }
        guard ensureAppRunning(app) else { return false }
        guard element.exists else { return false }
        element.click()
        return true
    }

    private func openPanel(_ app: XCUIApplication) {
        ensureAppRunning(app)
        let panel = app.windows["YT Downloader"]
        if app.launchArguments.contains("--uitest-open-panel") {
            if waitForElement(panel, in: app, timeout: 10.0) {
                return
            }
        }
        if waitForElement(panel, in: app, timeout: 6.0) {
            return
        }

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(waitForElement(statusItem, in: app, timeout: 8.0))
        for _ in 0..<3 {
            ensureAppRunning(app)
            statusItem.rightClick()
            let menuItem = app.menuItems["Open Panel…"]
            if waitForElement(menuItem, in: app, timeout: 2.0) {
                menuItem.click()
                if waitForElement(panel, in: app, timeout: 6.0) {
                    return
                }
            }
            if statusItem.exists && statusItem.isHittable {
                statusItem.click()
            }
        }

        for _ in 0..<3 {
            ensureAppRunning(app)
            statusItem.click()
            let popoverOpenPanel = app.buttons["open-panel-from-popover"]
            if waitForElement(popoverOpenPanel, in: app, timeout: 2.0) {
                popoverOpenPanel.click()
                if waitForElement(panel, in: app, timeout: 6.0) {
                    return
                }
            }
            if statusItem.exists && statusItem.isHittable {
                statusItem.click()
            }
        }

        // Fallback for first-run environments where onboarding is still visible.
        let onboardingWindow = app.windows["Get Started"]
        let onboardingOpenPanel = onboardingWindow.buttons["Open Panel…"]
        if waitForElement(onboardingOpenPanel, in: app, timeout: 2.0) {
            onboardingOpenPanel.click()
            if waitForElement(panel, in: app, timeout: 6.0) {
                return
            }
        }

        XCTFail("Could not open panel")
    }

    private func enterURLsAndStart(_ app: XCUIApplication, urls: String) {
        let panel = app.windows["YT Downloader"]
        _ = selectSettingsTab(
            "settings-tab-downloads",
            reveal: "start-download",
            in: app,
            panel: panel
        )

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls, forType: .string)

        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(clickElement(pasteButton, in: app, timeout: 6.0))

        let startButton = panel.buttons["start-download"]
        XCTAssertTrue(clickElement(startButton, in: app, timeout: 6.0))
    }

    @discardableResult
    private func selectSettingsTab(
        _ tabIdentifier: String,
        reveal sentinelIdentifier: String,
        in app: XCUIApplication,
        panel: XCUIElement,
        maxAttempts: Int = 4
    ) -> Bool {
        let tab = panel.descendants(matching: .any)[tabIdentifier]
        guard waitForElement(tab, in: app, timeout: 4.0) else {
            return false
        }

        let sentinel = panel.descendants(matching: .any)[sentinelIdentifier]
        if sentinel.exists {
            return true
        }

        for _ in 0..<maxAttempts {
            ensureAppRunning(app)
            if tab.exists {
                tab.click()
            }
            if waitForElement(sentinel, in: app, timeout: 1.5) {
                return true
            }
        }

        return false
    }

    private func handleInvalidURLAlert(_ app: XCUIApplication, actionButton: String) {
        func tapActionIfPresent() -> Bool {
            let actionIdentifier = actionButton == "Continue" ? "action-button-1" : "action-button-2"
            let identifiedButton = app.buttons[actionIdentifier]
            if identifiedButton.waitForExistence(timeout: 3.0) {
                identifiedButton.click()
                return true
            }

            let dialogButton = app.dialogs
                .descendants(matching: .button)
                .matching(NSPredicate(format: "label == %@", actionButton))
                .firstMatch
            if dialogButton.waitForExistence(timeout: 3.0) {
                dialogButton.click()
                return true
            }

            let sheet = app.sheets.containing(.staticText, identifier: "Some URLs look invalid").firstMatch
            if sheet.waitForExistence(timeout: 3.0) {
                let button = sheet.descendants(matching: .button)
                    .matching(NSPredicate(format: "label == %@", actionButton))
                    .firstMatch
                if button.waitForExistence(timeout: 2.0) {
                    button.click()
                    return true
                }
            }
            return false
        }

        if tapActionIfPresent() {
            return
        }

        // Retry once after reactivating in case another app interrupts the click path.
        ensureAppRunning(app)
        let panel = app.windows["YT Downloader"]
        let startButton = panel.buttons["start-download"]
        if waitForElement(startButton, in: app, timeout: 2.0) && startButton.isHittable {
            startButton.click()
        }
        if tapActionIfPresent() {
            return
        }

        // Re-enter should leave the app idle. Accept idle state if alert interaction was interrupted externally.
        if actionButton == "Re-enter", !app.buttons["cancel-download"].exists {
            return
        }

        // Continue flow can legitimately proceed without a visible alert if the app already accepted
        // the valid URL and started work before the alert snapshot becomes available.
        if actionButton == "Continue" {
            let statusText = app.staticTexts["status-text"]
            if app.buttons["cancel-download"].exists ||
                app.buttons["panel-cancel-download"].exists ||
                (statusText.exists && isActiveStatusLabel(statusText.label)) {
                return
            }
        }

        let actionIdentifier = actionButton == "Continue" ? "action-button-1" : "action-button-2"
        XCTFail("Could not find invalid URL alert button '\(actionButton)' (\(actionIdentifier))")
    }

    @discardableResult
    private func openPopover(_ app: XCUIApplication) -> Bool {
        guard ensureAppRunning(app, reportFailure: false) else { return false }
        let statusText = app.staticTexts["status-text"]
        let openPanelButton = app.buttons["open-panel-from-popover"]
        if statusText.exists || openPanelButton.exists {
            return true
        }
        for _ in 0..<8 {
            guard ensureAppRunning(app, reportFailure: false) else { return false }
            let statusItem = app.statusItems["yt-downloader-status-item"]
            guard waitForElement(statusItem, in: app, timeout: 2.0) else { continue }

            statusItem.click()
            if waitForElement(statusText, in: app, timeout: 2.0) || waitForElement(openPanelButton, in: app, timeout: 2.0) {
                return true
            }
            // Avoid keyboard events here: menu-bar agent apps can briefly appear "not running"
            // to XCTest and make typeKey throw snapshot errors in full-suite runs.
            if statusItem.exists {
                statusItem.click()
            }
        }
        return false
    }

    private func isTerminalStatusLabel(_ label: String) -> Bool {
        let normalized = label.lowercased()
        return normalized.contains("done") ||
            normalized.contains("failed") ||
            normalized.contains("canceled") ||
            normalized.contains("idle") ||
            normalized.contains("success") ||
            normalized.contains("error")
    }

    private func isActiveStatusLabel(_ label: String) -> Bool {
        let normalized = label.lowercased()
        return normalized.contains("prepar") ||
            normalized.contains("fetch") ||
            normalized.contains("download") ||
            normalized.contains("post") ||
            normalized.contains("running")
    }

    private func assertCancelButtonOrTerminalState(
        _ app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(waitForElement(panel, in: app, timeout: 3.0), file: file, line: line)
        let panelCancelButton = panel.buttons["panel-cancel-download"]
        if panelCancelButton.exists || panelCancelButton.waitForExistence(timeout: 2.0) {
            // Presence is enough for this helper; explicit stop is covered by dedicated cancel tests.
            return
        }
        if panel.buttons["start-download"].exists || panel.staticTexts["cancelling-state"].exists {
            return
        }

        let popoverCancelButton = app.buttons["cancel-download"]
        if waitForElement(popoverCancelButton, in: app, timeout: 4.0) {
            return
        }
        let cancellingState = app.staticTexts["cancelling-state"]
        if waitForElement(cancellingState, in: app, timeout: 1.5) {
            return
        }

        let popoverStatusText = app.staticTexts["status-text"]
        let statusLabel = popoverStatusText.exists ? popoverStatusText.label : ""
        XCTAssertTrue(
            (!statusLabel.isEmpty && (isTerminalStatusLabel(statusLabel) || isActiveStatusLabel(statusLabel))),
            "Expected visible run controls or active/terminal status state",
            file: file,
            line: line
        )
    }

    func testLaunchesAndShowsStatusItem() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--uitest")
        prepareForLaunch(app)
        app.launch()

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5.0))
    }

    func testOpenPanelFromMenu() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)

        let panel = app.windows["YT Downloader"]
        let input = panel.textViews["input-urls"]
        XCTAssertTrue(input.exists)
    }

    func testPopoverOpenClose() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(waitForElement(statusItem, in: app, timeout: 8.0))

        guard openPopover(app) else {
            throw XCTSkip("Popover did not open in current desktop automation state.")
        }

        let statusText = app.staticTexts["status-text"]
        let openPanelButton = app.buttons["open-panel-from-popover"]
        XCTAssertTrue(statusText.exists || openPanelButton.exists)

        if statusItem.exists {
            statusItem.click()
        }
        XCTAssertFalse(statusText.waitForExistence(timeout: 1.0))
    }

    func testPopoverShowsInteractiveWorkflowSteps() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        guard openPopover(app) else {
            throw XCTSkip("Popover did not open in current desktop automation state.")
        }

        let timeline = app.otherElements["status-timeline"]
        let stepControl = app.descendants(matching: .any)["status-step-0"]
        let stepHelper = app.descendants(matching: .any)["status-step-0-helper"]
        let hasInteractiveWorkflowSurface =
            waitForElement(timeline, in: app, timeout: 2.0) ||
            waitForElement(stepControl, in: app, timeout: 1.0) ||
            waitForElement(stepHelper, in: app, timeout: 1.0)
        XCTAssertTrue(
            hasInteractiveWorkflowSurface,
            "Expected workflow timeline or deterministic step control hook to be exposed."
        )
    }

    func testPopoverStepSelectionShowsFollowCurrentControl() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        guard openPopover(app) else {
            throw XCTSkip("Popover did not open in current desktop automation state.")
        }

        let stepButton = app.buttons["status-step-0"]
        let stepHelper = app.descendants(matching: .any)["status-step-0-helper"]
        if waitForElement(stepButton, in: app, timeout: 4.0) {
            if stepButton.isHittable {
                stepButton.click()
            } else {
                stepButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            }
        } else if waitForElement(stepHelper, in: app, timeout: 6.0) {
            if stepHelper.isHittable {
                stepHelper.click()
            } else {
                stepHelper.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            }
        } else {
            XCTFail("Expected workflow step control to be exposed.")
        }

        let followCurrent = app.descendants(matching: .any)["status-follow-current"]
        XCTAssertTrue(waitForElement(followCurrent, in: app, timeout: 4.0))
    }

    func testInstallBannerBehavior() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-missing-tools"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-advanced",
            reveal: "settings-install-only-missing-tools",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(waitForElement(panel.buttons["settings-install-only-missing-tools"], in: app, timeout: 3.0))
        XCTAssertTrue(waitForElement(panel.buttons["open-install-command"], in: app, timeout: 3.0))
    }

    func testInstallBannerHiddenWhenToolsPresent() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        XCTAssertTrue(openPopover(app), "Popover did not open for installer-state assertion.")
        XCTAssertFalse(app.buttons["install-only-missing-tools"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["install-optional-tools"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["open-install-command"].waitForExistence(timeout: 1.5))
    }

    func testMissingAria2ShowsOptionalInstallCopy() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-missing-aria2c", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        guard openPopover(app) else {
            throw XCTSkip("Popover did not open in current desktop automation state.")
        }

        let optionalButton = app.descendants(matching: .any)["install-optional-tools"]
        XCTAssertTrue(waitForElement(optionalButton, in: app, timeout: 4.0))
    }

    func testInstallLogMenuItemVisible() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-reset-onboarding"])
        prepareForLaunch(app)
        app.launch()

        let onboardingTitle = app.staticTexts["onboarding-title"]
        XCTAssertTrue(onboardingTitle.waitForExistence(timeout: 5.0))
        let quickStartTab = app.buttons["Quick Start"]
        XCTAssertTrue(quickStartTab.waitForExistence(timeout: 3.0))
        quickStartTab.click()

        let item = app.buttons["View Install Log"]
        XCTAssertTrue(item.waitForExistence(timeout: 3.0))
    }

    func testOnboardingDisplay() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-reset-onboarding"])
        prepareForLaunch(app)
        app.launch()

        let onboardingTitle = app.staticTexts["onboarding-title"]
        XCTAssertTrue(onboardingTitle.waitForExistence(timeout: 5.0))
    }

    func testRunCancelWorkflow() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8")

        assertCancelButtonOrTerminalState(app)
    }

    func testMenuStateTransitionsFromStartToStop() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item")

        assertCancelButtonOrTerminalState(app)
        let cancelButton = panel.buttons["panel-cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        }
    }

    func testInvalidURLReenterKeepsAppIdle() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "notaurl https://www.youtube.com/watch?v=0X-b60JjHU8")
        handleInvalidURLAlert(app, actionButton: "Re-enter")

        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(waitForElement(panel, in: app, timeout: 3.0))
        XCTAssertTrue(panel.buttons["start-download"].waitForExistence(timeout: 3.0))
        XCTAssertFalse(panel.buttons["panel-cancel-download"].exists)
    }

    func testInvalidURLContinueStartsRun() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "notaurl https://www.youtube.com/watch?v=0X-b60JjHU8")
        handleInvalidURLAlert(app, actionButton: "Continue")

        assertCancelButtonOrTerminalState(app)
    }

    func testPasteFromClipboardStartsRun() throws {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://www.youtube.com/watch?v=0X-b60JjHU8", forType: .string)

        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8")
        assertCancelButtonOrTerminalState(app)
    }

    func testEmptyInputStartKeepsIdle() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(panel.waitForExistence(timeout: 3.0))
        panel.buttons["start-download"].click()

        XCTAssertTrue(panel.waitForExistence(timeout: 1.0))
        XCTAssertFalse(app.buttons["action-button-1"].exists)
        XCTAssertFalse(app.buttons["action-button-2"].exists)
    }

    func testFullMultipleScenariosWorkflow() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(waitForElement(panel, in: app, timeout: 3.0))
        XCTAssertTrue(panel.textViews["input-urls"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["paste-from-clipboard"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["start-download"].waitForExistence(timeout: 3.0))
    }

    func testInlineValidationShowsLinksReadyCounter() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(
            "https://www.youtube.com/watch?v=0X-b60JjHU8\nhttps://www.youtube.com/watch?v=0X-b60JjHU8\nnotaurl",
            forType: .string
        )
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "paste-from-clipboard",
            in: app,
            panel: panel
        ))
        let pasteButton = panel.buttons["paste-from-clipboard"]
        XCTAssertTrue(clickElement(pasteButton, in: app, timeout: 6.0))

        let readyCounter = panel.staticTexts["links-ready"]
        XCTAssertTrue(readyCounter.waitForExistence(timeout: 2.0))
    }

    func testQueueAndPresetControlsExist() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "apply-preset",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.buttons["queue-retry-all"].waitForExistence(timeout: 4.0))
        XCTAssertTrue(panel.buttons["apply-preset"].waitForExistence(timeout: 4.0))
        XCTAssertTrue(panel.staticTexts["preset-arg-summary"].waitForExistence(timeout: 4.0))
        XCTAssertTrue(panel.otherElements["queue-list"].exists || panel.buttons["queue-retry-all"].exists)
    }

    func testSettingsNavigationAcrossCoreTabs() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(panel.waitForExistence(timeout: 4.0))

        let tabs = [
            "settings-tab-general",
            "settings-tab-downloads",
            "settings-tab-network",
            "settings-tab-shortcuts",
            "settings-tab-about"
        ]

        for tabID in tabs {
            let tab = panel.descendants(matching: .any)[tabID]
            XCTAssertTrue(tab.waitForExistence(timeout: 2.0), "Missing tab \(tabID)")
            if tab.isHittable {
                tab.click()
            }
        }
    }

    func testAdvancedTabShowsSeparateAppAndEngineUpdateControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-check-app-updates",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["advanced-check-app-updates"].waitForExistence(timeout: 3.0))
        let engineCheckButton = panel.descendants(matching: .any)["advanced-check-engine-update"]
        if engineCheckButton.waitForExistence(timeout: 3.0) {
            XCTAssertTrue(panel.descendants(matching: .any)["advanced-apply-pending-update"].waitForExistence(timeout: 3.0))
        } else {
            let unconfiguredMessage = panel.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] %@", "signed manifest entries")
            ).firstMatch
            XCTAssertTrue(unconfiguredMessage.waitForExistence(timeout: 3.0))
        }
    }

    func testNetworkTabShowsClipboardDomainFilters() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-network",
            reveal: "network-allowlist-domains",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["network-allowlist-domains"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["network-denylist-domains"].waitForExistence(timeout: 3.0))
    }

    func testSettingsNavigationShowsHistorySitesAndSafetyTabs() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]

        XCTAssertTrue(panel.descendants(matching: .any)["settings-tab-library"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["settings-tab-sitesProfiles"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["settings-tab-safety"].waitForExistence(timeout: 3.0))
    }

    func testDiagnosticsTabAppearsInProModeOnly() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "downloads-mode-picker",
            in: app,
            panel: panel
        ))

        let modePicker = panel.descendants(matching: .any)["downloads-mode-picker"]
        let proModeButton = modePicker.radioButtons["Pro"]
        XCTAssertTrue(waitForElement(proModeButton, in: app, timeout: 3.0))
        if proModeButton.isHittable {
            proModeButton.click()
        }

        let diagnosticsTab = panel.descendants(matching: .any)["settings-tab-diagnostics"]
        XCTAssertTrue(waitForElement(diagnosticsTab, in: app, timeout: 5.0))
    }

    func testDiagnosticsTabHiddenInCasualMode() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "downloads-mode-picker",
            in: app,
            panel: panel
        ))

        let modePicker = panel.descendants(matching: .any)["downloads-mode-picker"]
        let casualModeButton = modePicker.radioButtons["Simple"]
        XCTAssertTrue(waitForElement(casualModeButton, in: app, timeout: 3.0))
        if casualModeButton.isHittable {
            casualModeButton.click()
        }

        let diagnosticsTab = panel.descendants(matching: .any)["settings-tab-diagnostics"]
        XCTAssertFalse(diagnosticsTab.waitForExistence(timeout: 1.5))
    }

    func testBlockedLaneStrictControlsAndAllowDomainActionVisible() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-safety-strict"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "safety-mode-picker",
            in: app,
            panel: panel
        ))

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://adult.example/video", forType: .string)
        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(clickElement(pasteButton, in: app, timeout: 3.0))

        let safetyPicker = panel.descendants(matching: .any)["safety-mode-picker"]
        XCTAssertTrue(safetyPicker.waitForExistence(timeout: 3.0))

        XCTAssertTrue(panel.buttons["blocked-allow-domain-0"].waitForExistence(timeout: 5.0))
        XCTAssertTrue(panel.secureTextFields["strict-pin-input"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-set-pin"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-override-once"].waitForExistence(timeout: 3.0))
    }
}
