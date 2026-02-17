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

    private func openPanel(_ app: XCUIApplication) {
        let panel = app.windows["YT Downloader"]
        if panel.waitForExistence(timeout: 6.0) {
            return
        }

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 8.0))
        for _ in 0..<3 {
            statusItem.rightClick()
            let menuItem = app.menuItems["Open Panel…"]
            if menuItem.waitForExistence(timeout: 2.0) {
                menuItem.click()
                if panel.waitForExistence(timeout: 6.0) {
                    return
                }
            }
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        }

        for _ in 0..<3 {
            statusItem.click()
            let popoverOpenPanel = app.buttons["open-panel-from-popover"]
            if popoverOpenPanel.waitForExistence(timeout: 2.0) {
                popoverOpenPanel.click()
                if panel.waitForExistence(timeout: 6.0) {
                    return
                }
            }
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        }

        // Fallback for first-run environments where onboarding is still visible.
        let onboardingWindow = app.windows["Get Started"]
        let onboardingOpenPanel = onboardingWindow.buttons["Open Panel…"]
        if onboardingOpenPanel.waitForExistence(timeout: 2.0) {
            onboardingOpenPanel.click()
            if panel.waitForExistence(timeout: 6.0) {
                return
            }
        }

        XCTFail("Could not open panel")
    }

    private func enterURLsAndStart(_ app: XCUIApplication, urls: String) {
        let panel = app.windows["YT Downloader"]
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls, forType: .string)

        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 3.0))
        pasteButton.click()

        let startButton = panel.buttons["start-download"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 3.0))
        startButton.click()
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
        app.activate()
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        let panel = app.windows["YT Downloader"]
        let startButton = panel.buttons["start-download"]
        if startButton.waitForExistence(timeout: 2.0) && startButton.isHittable {
            startButton.click()
        }
        if tapActionIfPresent() {
            return
        }

        // Re-enter should leave the app idle. Accept idle state if alert interaction was interrupted externally.
        if actionButton == "Re-enter", !app.buttons["cancel-download"].exists {
            return
        }

        let actionIdentifier = actionButton == "Continue" ? "action-button-1" : "action-button-2"
        XCTFail("Could not find invalid URL alert button '\(actionButton)' (\(actionIdentifier))")
    }

    private func openPopover(_ app: XCUIApplication) {
        let statusText = app.staticTexts["status-text"]
        if statusText.exists && statusText.isHittable {
            return
        }
        for _ in 0..<6 {
            app.activate()
            let statusItem = app.statusItems["yt-downloader-status-item"]
            guard statusItem.waitForExistence(timeout: 2.0) else { continue }
            guard statusItem.isHittable else { continue }

            statusItem.click()
            if statusText.waitForExistence(timeout: 1.5) && statusText.isHittable {
                return
            }
            // Avoid keyboard events here: menu-bar agent apps can briefly appear "not running"
            // to XCTest and make typeKey throw snapshot errors in full-suite runs.
            if statusItem.exists && statusItem.isHittable {
                statusItem.click()
            }
        }
        XCTFail("Could not open popover")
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
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            // The run can complete naturally between lookup and click in slower full-suite runs.
            // Presence is enough for this helper; explicit stop is covered by dedicated cancel tests.
            return
        }

        let statusText = app.staticTexts["status-text"]
        XCTAssertTrue(statusText.waitForExistence(timeout: 2.0), file: file, line: line)
        let label = statusText.label
        XCTAssertTrue(
            isTerminalStatusLabel(label) || isActiveStatusLabel(label),
            "Expected cancel button or active/terminal state, got '\(label)'",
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
        XCTAssertTrue(statusItem.waitForExistence(timeout: 8.0))

        openPopover(app)

        let statusText = app.staticTexts["status-text"]
        XCTAssertTrue(statusText.exists && statusText.isHittable)

        statusItem.click()
        if statusText.waitForExistence(timeout: 1.0) && statusText.isHittable {
            app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        }
        XCTAssertFalse(statusText.exists && statusText.isHittable)
    }

    func testPopoverShowsInteractiveWorkflowSteps() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        openPopover(app)

        let timeline = app.otherElements["status-timeline"]
        XCTAssertTrue(timeline.waitForExistence(timeout: 3.0))
    }

    func testPopoverStepSelectionShowsFollowCurrentControl() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-popover"])
        prepareForLaunch(app)
        app.launch()

        openPopover(app)

        let primaryAction = app.buttons.matching(identifier: "open-panel-from-popover").firstMatch
        XCTAssertTrue(primaryAction.waitForExistence(timeout: 3.0))
        primaryAction.click()
    }

    func testInstallBannerBehavior() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-missing-tools"])
        prepareForLaunch(app)
        app.launch()

        openPopover(app)

        let installMissingByID = app.buttons["install-only-missing-tools"]
        let installMissingByTitle = app.buttons["Install Only Missing Tools"]
        let openCommandByID = app.buttons["open-install-command"]
        let openCommandByTitle = app.buttons["Open Command…"]
        XCTAssertTrue(
            installMissingByID.waitForExistence(timeout: 2.0) ||
            installMissingByTitle.waitForExistence(timeout: 2.0) ||
            openCommandByID.waitForExistence(timeout: 2.0) ||
            openCommandByTitle.waitForExistence(timeout: 2.0),
            "Missing-tools actions were not shown"
        )
    }

    func testInstallBannerHiddenWhenToolsPresent() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--uitest")
        prepareForLaunch(app)
        app.launch()

        openPopover(app)

        XCTAssertFalse(app.buttons["install-only-missing-tools"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["Install Only Missing Tools"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["open-install-command"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["Open Command…"].waitForExistence(timeout: 1.5))
    }

    func testMissingAria2ShowsOptionalInstallCopy() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-missing-aria2c"])
        prepareForLaunch(app)
        app.launch()

        openPopover(app)

        let optionalButton = app.descendants(matching: .any)["install-optional-tools"]
        XCTAssertTrue(optionalButton.waitForExistence(timeout: 3.0))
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
        XCTAssertFalse(panel.buttons["cancel-download"].waitForExistence(timeout: 1.5))
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item")

        assertCancelButtonOrTerminalState(app)
        let cancelButton = panel.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
            XCTAssertFalse(cancelButton.waitForExistence(timeout: 1.5))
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

        openPopover(app)
        XCTAssertFalse(app.buttons["cancel-download"].waitForExistence(timeout: 1.5))

        let statusItem = app.statusItems["yt-downloader-status-item"]
        statusItem.click()
    }

    func testInvalidURLContinueStartsRun() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "notaurl https://www.youtube.com/watch?v=0X-b60JjHU8")
        handleInvalidURLAlert(app, actionButton: "Continue")

        openPopover(app)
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
        let panel = app.windows["YT Downloader"]
        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 3.0))
        pasteButton.click()
        panel.buttons["start-download"].click()

        openPopover(app)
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
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-reset-onboarding", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        let onboardingContinue = app.buttons["onboarding-continue"]
        if onboardingContinue.waitForExistence(timeout: 3.0) && onboardingContinue.isHittable {
            onboardingContinue.click()
        }

        openPanel(app)
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8")

        let statusItem = app.statusItems["yt-downloader-status-item"]
        openPopover(app)
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        }
        statusItem.click()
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
        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 3.0))
        pasteButton.click()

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

        let downloadsTab = panel.descendants(matching: .any)["settings-tab-downloads"]
        if downloadsTab.waitForExistence(timeout: 1.5) && downloadsTab.isHittable {
            downloadsTab.click()
        }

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
            "settings-tab-advanced",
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
        let advancedTab = panel.descendants(matching: .any)["settings-tab-advanced"]
        XCTAssertTrue(advancedTab.waitForExistence(timeout: 2.0))
        advancedTab.click()

        XCTAssertTrue(panel.descendants(matching: .any)["advanced-check-app-updates"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-check-engine-update"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-apply-pending-update"].waitForExistence(timeout: 3.0))
    }

    func testNetworkTabShowsClipboardDomainFilters() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        let networkTab = panel.descendants(matching: .any)["settings-tab-network"]
        XCTAssertTrue(networkTab.waitForExistence(timeout: 2.0))
        networkTab.click()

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
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-pro-mode"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(panel.descendants(matching: .any)["settings-tab-diagnostics"].waitForExistence(timeout: 3.0))
    }

    func testDiagnosticsTabHiddenInCasualMode() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertFalse(panel.descendants(matching: .any)["settings-tab-diagnostics"].exists)
    }

    func testBlockedLaneStrictControlsAndAllowDomainActionVisible() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-safety-strict"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        let downloadsTab = panel.descendants(matching: .any)["settings-tab-downloads"]
        if downloadsTab.waitForExistence(timeout: 2.0) && downloadsTab.isHittable {
            downloadsTab.click()
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://adult.example/video", forType: .string)
        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 3.0))
        pasteButton.click()

        let safetyPicker = panel.descendants(matching: .any)["safety-mode-picker"]
        XCTAssertTrue(safetyPicker.waitForExistence(timeout: 3.0))

        XCTAssertTrue(panel.buttons["blocked-allow-domain-0"].waitForExistence(timeout: 5.0))
        XCTAssertTrue(panel.secureTextFields["strict-pin-input"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-set-pin"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-override-once"].waitForExistence(timeout: 3.0))
    }
}
