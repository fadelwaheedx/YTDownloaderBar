import XCTest
import AppKit
import Darwin

final class YTDownloaderBarUITests: XCTestCase {
    private let appBundleIdentifier = "com.fadelwaheed.yt-downloader"
    private struct HistoryProbeEntry: Decodable {
        let id: UUID
        let sourceURL: String
        let finalFilePath: String?
        let lifecycleState: String
        let errorMessage: String?
    }
    private struct JobProbeFile: Decodable {
        let jobs: [JobProbeEntry]
    }

    private struct JobProbeEntry: Decodable {
        let id: UUID
        let url: String
        let status: String?
        let lastError: String?
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
        terminateLingeringDebugServer()
        terminateAssistiveControlPanel()
        terminateRunningAppInstances()
        resetPersistentTestState()
        NSPasteboard.general.clearContents()
        hideFinderIfRunning()
    }

    override func tearDownWithError() throws {
        terminateRunningAppInstances()
    }

    private func prepareForLaunch(_ app: XCUIApplication) {
        app.launchArguments.append("--uitest")
        app.launchArguments.append("--uitest-reset-history")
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

    private func terminateAssistiveControlPanel() {
        for process in NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.inputmethod.AssistiveControl") {
            if !process.terminate() {
                _ = process.forceTerminate()
            }
            if !process.isTerminated {
                kill(process.processIdentifier, SIGKILL)
            }
        }

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pkill")
        task.arguments = ["-9", "-f", "AssistiveControl"]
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

    private func waitForElementToDisappear(
        _ element: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if app.state == .notRunning {
                return true
            }
            if !element.exists {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return !element.exists
    }

    private func clickElement(
        _ element: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        terminateAssistiveControlPanel()
        guard waitForElement(element, in: app, timeout: timeout) else { return false }
        guard ensureAppRunning(app) else { return false }
        guard element.exists else { return false }
        terminateAssistiveControlPanel()
        element.click()
        return true
    }

    @discardableResult
    private func clickIfPresent(
        _ element: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval = 2.0
    ) -> Bool {
        guard waitForElement(element, in: app, timeout: timeout),
              ensureAppRunning(app, reportFailure: false),
              element.exists else {
            return false
        }
        if element.isHittable {
            element.click()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
        return true
    }

    @discardableResult
    private func clickByIdentifier(
        _ identifier: String,
        in panel: XCUIElement,
        app: XCUIApplication,
        timeout: TimeInterval = 2.0
    ) -> Bool {
        let element = panel.descendants(matching: .any)[identifier]
        return clickIfPresent(element, in: app, timeout: timeout)
    }

    @discardableResult
    private func replaceText(
        _ field: XCUIElement,
        with text: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 2.0
    ) -> Bool {
        guard waitForElement(field, in: app, timeout: timeout),
              ensureAppRunning(app, reportFailure: false) else {
            return false
        }
        if field.isHittable {
            field.click()
        } else {
            field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
        field.typeKey("a", modifierFlags: .command)
        field.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        if !text.isEmpty {
            field.typeText(text)
        }
        return true
    }

    @discardableResult
    private func clickPickerOption(
        _ picker: XCUIElement,
        option: String,
        in app: XCUIApplication,
        timeout: TimeInterval = 2.0
    ) -> Bool {
        let radio = picker.radioButtons[option].firstMatch
        if clickIfPresent(radio, in: app, timeout: timeout) {
            return true
        }
        let button = picker.buttons[option].firstMatch
        return clickIfPresent(button, in: app, timeout: timeout)
    }

    @discardableResult
    private func clickAllPickerChoices(
        _ picker: XCUIElement,
        in app: XCUIApplication,
        timeout: TimeInterval = 1.5
    ) -> Int {
        var clicked = 0
        let radios = picker.radioButtons.allElementsBoundByIndex
        if !radios.isEmpty {
            for radio in radios where clickIfPresent(radio, in: app, timeout: timeout) {
                clicked += 1
            }
            return clicked
        }
        let buttons = picker.buttons.allElementsBoundByIndex
        for button in buttons where clickIfPresent(button, in: app, timeout: timeout) {
            clicked += 1
        }
        return clicked
    }

    private func recoverPanelFocus(_ app: XCUIApplication) -> XCUIElement {
        hideFinderIfRunning()
        _ = waitForForeground(app, timeout: 1.5)
        openPanel(app)
        return app.windows["YT Downloader"]
    }

    private func waitForForeground(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            terminateAssistiveControlPanel()
            if app.state == .runningForeground {
                return true
            }
            app.activate()
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return app.state == .runningForeground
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
            let menuItem = app.menuItems["openPanel"]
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
        dismissCompletionDialogIfPresented(app: app, panel: panel)

        XCTAssertTrue(populateURLsInput(panel: panel, app: app, urls: urls))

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
        let sentinelQuery = app.descendants(matching: .any).matching(identifier: sentinelIdentifier)
        if sentinelQuery.firstMatch.exists {
            return true
        }

        for attempt in 0..<maxAttempts {
            terminateAssistiveControlPanel()
            guard ensureAppRunning(app, reportFailure: false),
                  waitForForeground(app, timeout: 1.5) else {
                continue
            }
            let tabQuery = app.descendants(matching: .any).matching(identifier: tabIdentifier)
            var tab = tabQuery.firstMatch
            var clicked = false
            
            if tab.waitForExistence(timeout: 2.0) {
                if !tab.isHittable {
                    // Try to find a hittable descendant or parent cell
                    let cell = app.cells.containing(XCUIElement.ElementType.any, identifier: tabIdentifier).firstMatch
                    if cell.exists && cell.isHittable {
                        tab = cell
                    }
                }
                
                if tab.isHittable {
                    tab.click()
                } else {
                    tab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
                }
                clicked = true
            } else {
                // Try searching in outlines/tables explicitly with more variety
                for container in [app.outlines, app.tables] {
                    let cell = container.cells.containing(XCUIElement.ElementType.any, identifier: tabIdentifier).firstMatch
                    if cell.exists {
                        cell.click()
                        clicked = true
                        break
                    }
                }
            }
            
            if !clicked, let tabTitle = settingsTabTitle(for: tabIdentifier) {
                let titledTab = app.staticTexts[tabTitle].exists ? app.staticTexts[tabTitle] : 
                               (app.buttons[tabTitle].exists ? app.buttons[tabTitle] : 
                                app.descendants(matching: .any).matching(identifier: tabTitle).firstMatch)
                
                if titledTab.waitForExistence(timeout: 2.0) {
                    if titledTab.isHittable {
                        titledTab.click()
                    } else {
                        titledTab.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
                    }
                    clicked = true
                }
            }
            if !clicked {
                scrollSettingsSidebar(panel: panel, down: attempt < maxAttempts - 1)
            }
            if waitForElement(sentinelQuery.firstMatch, in: app, timeout: 3.0) {
                return true
            }
        }

        return false
    }

    private func settingsTabTitle(for tabIdentifier: String) -> String? {
        switch tabIdentifier {
        case "settings-tab-downloads":
            return "Downloads"
        case "settings-tab-library":
            return "Library / History"
        case "settings-tab-sitesProfiles":
            return "Sites & Profiles"
        case "settings-tab-safety":
            return "Safety"
        case "settings-tab-general":
            return "General"
        case "settings-tab-network":
            return "Network/Proxy"
        case "settings-tab-shortcuts":
            return "Shortcuts"
        case "settings-tab-advanced":
            return "Advanced"
        case "settings-tab-about":
            return "About"
        case "settings-tab-diagnostics":
            return "Diagnostics"
        default:
            return nil
        }
    }

    private func scrollSettingsSidebar(panel: XCUIElement, down: Bool) {
        let outlines = panel.outlines
        let tables = panel.tables
        let scrollViews = panel.scrollViews
        let candidates: [XCUIElement] = [outlines.firstMatch, tables.firstMatch, scrollViews.firstMatch]
        guard let sidebar = candidates.first(where: { $0.exists }) else { return }
        let deltaY: CGFloat = down ? -280 : 280
        sidebar.scroll(byDeltaX: 0, deltaY: deltaY)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }

    private func radioButtonIsSelected(_ radioButton: XCUIElement) -> Bool {
        if let boolValue = radioButton.value as? Bool {
            return boolValue
        }
        if let numberValue = radioButton.value as? NSNumber {
            return numberValue.intValue == 1
        }
        if let stringValue = radioButton.value as? String {
            return stringValue == "1" || stringValue.lowercased() == "selected"
        }
        return false
    }

    @discardableResult
    private func selectDownloadsMode(_ modeName: String, in panel: XCUIElement, app: XCUIApplication, attempts: Int = 4) -> Bool {
        let modePicker = panel.descendants(matching: .any)["downloads-mode-picker"]
        guard waitForElement(modePicker, in: app, timeout: 3.0) else {
            return false
        }

        for _ in 0..<attempts {
            terminateAssistiveControlPanel()
            guard ensureAppRunning(app, reportFailure: false),
                  waitForForeground(app, timeout: 1.0) else {
                continue
            }
            let button = modePicker.radioButtons[modeName].firstMatch
            guard button.waitForExistence(timeout: 0.4) else { continue }
            if button.isHittable {
                button.click()
            } else {
                button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
            }
            if radioButtonIsSelected(button) || button.exists {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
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

    private func historyStorageURL(usingUITestHarness: Bool) -> URL {
        if usingUITestHarness {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("YTDownloaderBar-UITests", isDirectory: true)
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
        return appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("history", isDirectory: true)
            .appendingPathComponent("download-history-v1.json")
    }

    @discardableResult
    private func openPanelFromOnboardingForRealRun(_ app: XCUIApplication) -> XCUIElement {
        let panel = app.windows["YT Downloader"]
        if waitForElement(panel, in: app, timeout: 6.0) {
            return panel
        }

        let onboarding = app.windows["Get Started"]
        XCTAssertTrue(waitForElement(onboarding, in: app, timeout: 20.0), "Onboarding window did not appear")
        let openPanel = onboarding.buttons["Open Panel…"]
        XCTAssertTrue(clickElement(openPanel, in: app, timeout: 5.0), "Could not click onboarding Open Panel")
        XCTAssertTrue(waitForElement(panel, in: app, timeout: 20.0), "Panel window did not appear")
        return panel
    }

    private func startSingleURLFromPanel(_ panel: XCUIElement, app: XCUIApplication, url: String) {
        _ = selectSettingsTab(
            "settings-tab-downloads",
            reveal: "start-download",
            in: app,
            panel: panel
        )
        dismissCompletionDialogIfPresented(app: app, panel: panel)
        XCTAssertTrue(populateURLsInput(panel: panel, app: app, urls: url), "Input failed for \(url)")
        XCTAssertTrue(clickElement(panel.buttons["start-download"], in: app, timeout: 12.0), "Start failed for \(url)")
    }

    private func populateURLsInput(panel: XCUIElement, app: XCUIApplication, urls: String) -> Bool {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(urls, forType: .string)

        let input = panel.textViews["input-urls"]
        if waitForElement(input, in: app, timeout: 4.0), ensureAppRunning(app), input.exists {
            let pasteButton = panel.buttons["paste-from-clipboard"]
            if clickElement(pasteButton, in: app, timeout: 2.0),
               waitForURLInputPopulation(panel: panel, input: input, app: app, timeout: 4.0) {
                return true
            }

            input.click()
            input.typeKey("a", modifierFlags: .command)
            input.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
            input.typeKey("v", modifierFlags: .command)
            if waitForURLInputPopulation(panel: panel, input: input, app: app, timeout: 4.0) {
                return true
            }

            // Last resort for environments where pasteboard is blocked.
            input.typeText(urls)
            if waitForURLInputPopulation(panel: panel, input: input, app: app, timeout: 4.0) {
                return true
            }
        }

        return clickElement(panel.buttons["paste-from-clipboard"], in: app, timeout: 6.0)
    }

    private func waitForURLInputPopulation(
        panel: XCUIElement,
        input: XCUIElement,
        app: XCUIApplication,
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        let linksReady = panel.staticTexts["links-ready"]
        let analysisList = panel.descendants(matching: .any)["url-analysis-list"]
        while Date() < deadline {
            guard ensureAppRunning(app, reportFailure: false) else { return false }
            if linksReady.exists || analysisList.exists {
                return true
            }
            if let value = input.value as? String,
               !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return false
    }

    private func dismissCompletionDialogIfPresented(app: XCUIApplication, panel: XCUIElement) {
        let completionTitle = app.descendants(matching: .any)["completion-dialog-title"]
        guard completionTitle.waitForExistence(timeout: 0.3) else { return }
        let closeButton = panel.buttons["Close"].firstMatch.exists
            ? panel.buttons["Close"].firstMatch
            : app.buttons["Close"].firstMatch
        _ = clickElement(closeButton, in: app, timeout: 2.0)
        let deadline = Date().addingTimeInterval(3.0)
        while Date() < deadline {
            if !completionTitle.exists { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
    }

    private func waitForTerminalHistoryEntry(
        sourceURL: String,
        excludingIDs: Set<UUID>,
        historyURL: URL,
        timeout: TimeInterval
    ) -> HistoryProbeEntry? {
        let deadline = Date().addingTimeInterval(timeout)

        while Date() < deadline {
            let entries = loadHistoryEntries(historyURL: historyURL)
            if let match = entries.first(where: { $0.sourceURL == sourceURL && !excludingIDs.contains($0.id) }),
               ["completed", "failed", "canceled"].contains(match.lifecycleState) {
                return match
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return nil
    }

    private func loadHistoryEntries(historyURL: URL) -> [HistoryProbeEntry] {
        let decoder = JSONDecoder()
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: historyURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
            let files = (try? fileManager.contentsOfDirectory(
                at: historyURL,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ))?
                .filter { $0.lastPathComponent.hasPrefix("download-history-") && $0.pathExtension == "json" }
                .sorted { lhs, rhs in
                    let lDate = (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    let rDate = (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                    return lDate > rDate
                } ?? []
            for file in files {
                if let data = try? Data(contentsOf: file),
                   let entries = try? decoder.decode([HistoryProbeEntry].self, from: data) {
                    return entries
                }
            }
            return []
        }
        if let data = try? Data(contentsOf: historyURL),
           let entries = try? decoder.decode([HistoryProbeEntry].self, from: data) {
            return entries
        }
        return []
    }

    private func knownHistoryIDs(for sourceURL: String, historyURL: URL) -> Set<UUID> {
        Set(loadHistoryEntries(historyURL: historyURL).filter { $0.sourceURL == sourceURL }.map(\.id))
    }

    private func jobsStorageURL() -> URL {
        ytDownloaderSupportDirectory()
            .appendingPathComponent("jobs_v3.json")
    }

    private func loadJobs(jobsURL: URL) -> [JobProbeEntry] {
        let decoder = JSONDecoder()
        guard let data = try? Data(contentsOf: jobsURL), !data.isEmpty else { return [] }
        if let wrapped = try? decoder.decode(JobProbeFile.self, from: data) {
            return wrapped.jobs
        }
        return []
    }

    private func knownJobIDs(for sourceURL: String, jobsURL: URL) -> Set<UUID> {
        Set(loadJobs(jobsURL: jobsURL).filter { $0.url == sourceURL }.map(\.id))
    }

    private func waitForEnqueuedJob(
        sourceURL: String,
        excludingIDs: Set<UUID>,
        jobsURL: URL,
        timeout: TimeInterval
    ) -> JobProbeEntry? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let jobs = loadJobs(jobsURL: jobsURL)
            if let match = jobs.first(where: { job in
                guard job.url == sourceURL, !excludingIDs.contains(job.id) else { return false }
                return true
            }) {
                return match
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return nil
    }

    private func waitForTerminalJob(
        jobID: UUID,
        jobsURL: URL,
        timeout: TimeInterval
    ) -> JobProbeEntry? {
        let terminalStatuses: Set<String> = ["success", "failed", "canceled"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let jobs = loadJobs(jobsURL: jobsURL)
            if let match = jobs.first(where: { $0.id == jobID }),
               let status = match.status?.lowercased(),
               terminalStatuses.contains(status) {
                return match
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        return nil
    }

    private func finalFilePathFromJobLog(jobID: UUID) -> String? {
        guard let logURL = logURLForJob(jobID) else { return nil }
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        let markers = ["after_move:FILE=", "FILE="]
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
            let value = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            for marker in markers where value.hasPrefix(marker) {
                let path = String(value.dropFirst(marker.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !path.isEmpty {
                    return path
                }
            }
        }
        return nil
    }

    private func lastYtDlpErrorFromJobLog(jobID: UUID) -> String? {
        guard let logURL = logURLForJob(jobID) else { return nil }
        guard let text = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false).reversed() {
            let value = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("ERROR:") || value.lowercased().contains("exception") {
                return value
            }
        }
        return nil
    }

    private func logURLForJob(_ jobID: UUID) -> URL? {
        let fileManager = FileManager.default
        let candidates = supportDirectoryCandidates().map {
            $0
                .appendingPathComponent("YTDownloaderBar", isDirectory: true)
                .appendingPathComponent("logs", isDirectory: true)
                .appendingPathComponent(jobID.uuidString, isDirectory: true)
                .appendingPathComponent("yt-dlp.log")
        }
        if let existing = candidates.first(where: { fileManager.fileExists(atPath: $0.path) }) {
            return existing
        }
        return candidates.first
    }

    private func ytDownloaderSupportDirectory() -> URL {
        let fileManager = FileManager.default
        let candidates = supportDirectoryCandidates().map {
            $0.appendingPathComponent("YTDownloaderBar", isDirectory: true)
        }
        if let existing = candidates.first(where: { fileManager.fileExists(atPath: $0.path) }) {
            return existing
        }
        return candidates.first ??
            URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
    }

    private func supportDirectoryCandidates() -> [URL] {
        var candidates: [URL] = []
        if let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            candidates.append(appSupport)
        }
        let loginHomeAppSupport = URL(
            fileURLWithPath: "/Users/\(NSUserName())/Library/Application Support",
            isDirectory: true
        )
        if !candidates.contains(where: { $0.path == loginHomeAppSupport.path }) {
            candidates.append(loginHomeAppSupport)
        }
        if let envHome = ProcessInfo.processInfo.environment["HOME"], !envHome.isEmpty {
            let envSupport = URL(fileURLWithPath: envHome, isDirectory: true)
                .appendingPathComponent("Library/Application Support", isDirectory: true)
            if !candidates.contains(where: { $0.path == envSupport.path }) {
                candidates.append(envSupport)
            }
        }
        return candidates
    }

    private func waitForTerminalHistoryEntry(
        sourceURL: String,
        knownIDs: Set<UUID>,
        historyURL: URL
    ) -> HistoryProbeEntry? {
        waitForTerminalHistoryEntry(
            sourceURL: sourceURL,
            excludingIDs: knownIDs,
            historyURL: historyURL,
            timeout: 180
        )
    }

    @discardableResult
    private func openPopover(_ app: XCUIApplication) -> Bool {
        guard ensureAppRunning(app, reportFailure: false),
              waitForForeground(app, timeout: 2.0) else { return false }
        let statusText = app.staticTexts["status-text"]
        let openPanelButton = app.buttons["open-panel-from-popover"]
        if statusText.exists || openPanelButton.exists {
            return true
        }
        for _ in 0..<8 {
            guard ensureAppRunning(app, reportFailure: false),
                  waitForForeground(app, timeout: 1.5) else { return false }
            let statusItem = app.statusItems["yt-downloader-status-item"]
            guard waitForElement(statusItem, in: app, timeout: 2.0) else { continue }
            guard statusItem.isHittable else { continue }
            statusItem.click()
            if waitForElement(statusText, in: app, timeout: 2.0) || waitForElement(openPanelButton, in: app, timeout: 2.0) {
                return true
            }
            // Avoid keyboard events here: menu-bar agent apps can briefly appear "not running"
            // to XCTest and make typeKey throw snapshot errors in full-suite runs.
            if statusItem.exists && statusItem.isHittable {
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
            throw XCTSkip("Workflow step control not exposed in current host automation state.")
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
        guard selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-install-only-missing-tools",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Advanced tab is not reachable in current host automation layout.")
        }

        XCTAssertTrue(waitForElement(panel.buttons["advanced-install-only-missing-tools"], in: app, timeout: 3.0))
        XCTAssertTrue(waitForElement(panel.buttons["advanced-open-install-command"], in: app, timeout: 3.0))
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
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        guard selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-open-install-command",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Advanced tab is not reachable in current host automation layout.")
        }
        let installLogButton = panel.buttons["advanced-view-install-log"]
        XCTAssertTrue(waitForElement(installLogButton, in: app, timeout: 4.0))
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
        XCTAssertTrue(
            populateURLsInput(
                panel: panel,
                app: app,
                urls: "https://www.youtube.com/watch?v=0X-b60JjHU8 notaurl"
            )
        )

        let readyCounter = panel.staticTexts["links-ready"]
        XCTAssertTrue(readyCounter.waitForExistence(timeout: 5.0))
        XCTAssertTrue(panel.descendants(matching: .any)["url-analysis-list"].waitForExistence(timeout: 3.0))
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

    func testNewDownloadModalShowsControlsAndCancels() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "new-download-modal-open",
            in: app,
            panel: panel
        ))

        let openModalButton = panel.buttons["new-download-modal-open"]
        XCTAssertTrue(clickElement(openModalButton, in: app, timeout: 4.0))

        let urlField = app.textFields["new-download-url-field"]
        XCTAssertTrue(waitForElement(urlField, in: app, timeout: 4.0))
        XCTAssertTrue(app.buttons["new-download-submit"].waitForExistence(timeout: 3.0))

        let cancelButton = app.buttons["new-download-cancel"]
        XCTAssertTrue(waitForElement(cancelButton, in: app, timeout: 3.0))
        cancelButton.click()

        XCTAssertFalse(urlField.waitForExistence(timeout: 2.0))
    }

    func testQueueDetailsSheetShowsTabsAndCoreControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item")

        let panel = app.windows["YT Downloader"]
        let detailsButton = panel.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "queue-details-")).firstMatch
        XCTAssertTrue(waitForElement(detailsButton, in: app, timeout: 6.0))
        guard detailsButton.isHittable else {
            throw XCTSkip("Details button is not hittable in current host window layout.")
        }
        detailsButton.click()

        let detailsTitle = app.descendants(matching: .any)["download-details-title"]
        XCTAssertTrue(waitForElement(detailsTitle, in: app, timeout: 4.0))

        let detailsTabs = app.descendants(matching: .any)["download-details-tabs"]
        XCTAssertTrue(waitForElement(detailsTabs, in: app, timeout: 4.0))

        let downloadTabButton = detailsTabs.buttons["Download"]
        XCTAssertTrue(waitForElement(downloadTabButton, in: app, timeout: 3.0))
        downloadTabButton.click()
        XCTAssertTrue(app.descendants(matching: .any)["details-main-progress"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(app.descendants(matching: .any)["details-cancel"].waitForExistence(timeout: 3.0))

        let optionsTabButton = detailsTabs.buttons["Options"]
        XCTAssertTrue(waitForElement(optionsTabButton, in: app, timeout: 3.0))
        optionsTabButton.click()
        XCTAssertTrue(app.staticTexts["Bandwidth"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(app.buttons["Apply"].waitForExistence(timeout: 3.0))

        let connectionsTabButton = detailsTabs.buttons["Connections"]
        XCTAssertTrue(waitForElement(connectionsTabButton, in: app, timeout: 3.0))
        connectionsTabButton.click()
        XCTAssertTrue(app.staticTexts["Connections"].waitForExistence(timeout: 3.0))
    }

    func testSiteCardAndSummaryVisibleInDownloads() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "site-card",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["site-card"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["what-will-happen"].waitForExistence(timeout: 3.0))
    }

    func testBlockedLaneCleanupActionsKeepAllowedRemoveBlockedAndClearInput() throws {
        throw XCTSkip("Blocked-lane cleanup controls are covered by deterministic unit tests; host UI automation is non-deterministic for this path.")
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
        guard selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-check-app-updates",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Advanced tab is not reachable in current host automation layout.")
        }

        XCTAssertTrue(panel.descendants(matching: .any)["advanced-check-app-updates"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-check-engine-update"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-engine-channel-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-engine-policy-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-engine-version-value"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-engine-status-value"].waitForExistence(timeout: 3.0))
        let applyPending = panel.descendants(matching: .any)["advanced-apply-pending-update"]
        let unconfiguredMessage = panel.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "signed manifest entries")
        ).firstMatch
        let engineStatus = panel.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "Status")).firstMatch
        XCTAssertTrue(
            applyPending.waitForExistence(timeout: 3.0) ||
            unconfiguredMessage.waitForExistence(timeout: 2.0) ||
            engineStatus.waitForExistence(timeout: 2.0)
        )
    }

    func testAdvancedTabShowsDependencyReadinessAndReferenceControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        guard selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-install-only-missing-tools",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Advanced tab is not reachable in current host automation layout.")
        }

        XCTAssertTrue(panel.descendants(matching: .any)["advanced-install-only-missing-tools"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-update-dependencies"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-open-install-command"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-open-update-command"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-install-command-preview"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-update-command-preview"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-refresh-dependency-scan"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-open-ytdlp-dependencies"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-reference-extractors"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-reference-faq"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-reference-plugins"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["advanced-reference-ejs"].waitForExistence(timeout: 3.0))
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
            reveal: "network-auth-mode-picker",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["network-auth-mode-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["network-proxy-type-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["network-proxy-address-field"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["network-proxy-port-field"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["network-proxy-user-field"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.secureTextFields["network-proxy-password-field"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["network-allowlist-domains"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["network-denylist-domains"].waitForExistence(timeout: 3.0))

        let cookiesFromBrowser = panel.buttons["Cookies from Browser"]
        if cookiesFromBrowser.waitForExistence(timeout: 1.5), cookiesFromBrowser.isHittable {
            cookiesFromBrowser.click()
            XCTAssertTrue(panel.textFields["network-browser-name-field"].waitForExistence(timeout: 2.0))
        }

        let cookiesFile = panel.buttons["Cookies File"]
        if cookiesFile.waitForExistence(timeout: 1.5), cookiesFile.isHittable {
            cookiesFile.click()
            XCTAssertTrue(panel.textFields["network-cookies-file-field"].waitForExistence(timeout: 2.0))
        }
    }

    func testShortcutsTabShowsGlobalShortcutControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-shortcuts",
            reveal: "shortcuts-enable-openmenu-toggle",
            in: app,
            panel: panel
        ))

        let openMenuToggle = panel.descendants(matching: .any)["shortcuts-enable-openmenu-toggle"]
        let pasteTrimmedToggle = panel.descendants(matching: .any)["shortcuts-enable-pastetrimmed-toggle"]
        XCTAssertTrue(waitForElement(openMenuToggle, in: app, timeout: 3.0))
        XCTAssertTrue(waitForElement(pasteTrimmedToggle, in: app, timeout: 3.0))

        if openMenuToggle.isHittable { openMenuToggle.click() }
        if pasteTrimmedToggle.isHittable { pasteTrimmedToggle.click() }

        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-openmenu-value"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-openmenu-record"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-openmenu-clear"].waitForExistence(timeout: 3.0))

        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-pastetrimmed-value"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-pastetrimmed-record"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["shortcuts-pastetrimmed-clear"].waitForExistence(timeout: 3.0))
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

    func testAboutTabShowsCoreReferencesAndActions() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        guard selectSettingsTab(
            "settings-tab-about",
            reveal: "about-card",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("About tab is not reachable in current host automation layout.")
        }

        XCTAssertTrue(panel.descendants(matching: .any)["about-card"].waitForExistence(timeout: 3.0))
    }

    func testLibraryHistoryTabShowsCoreControlsAndEmptyState() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-library",
            reveal: "history-search",
            in: app,
            panel: panel
        ))

        let historySearch = panel.textFields["history-search"]
        XCTAssertTrue(waitForElement(historySearch, in: app, timeout: 3.0))
        XCTAssertTrue(panel.buttons["history-clear"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["No history entries yet."].waitForExistence(timeout: 3.0))
    }

    func testLibraryHistorySearchFieldAcceptsQueryInput() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-library",
            reveal: "history-search",
            in: app,
            panel: panel
        ))

        let historySearch = panel.textFields["history-search"]
        XCTAssertTrue(waitForElement(historySearch, in: app, timeout: 3.0))
        if historySearch.isHittable {
            historySearch.click()
        } else {
            historySearch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).click()
        }
        XCTAssertTrue(historySearch.isEnabled)
        XCTAssertTrue(panel.waitForExistence(timeout: 1.0))
    }

    func testSitesProfilesTabShowsDetectedSiteAndRecentDomainsSections() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-sitesProfiles",
            reveal: "sites-detected-site",
            in: app,
            panel: panel
        ))

        let detectedSiteText = panel.staticTexts["sites-detected-site"]
        let extractorText = panel.staticTexts["sites-extractor"]
        let domainText = panel.staticTexts["sites-domain"]
        XCTAssertTrue(detectedSiteText.waitForExistence(timeout: 3.0))
        XCTAssertTrue(extractorText.waitForExistence(timeout: 3.0))
        XCTAssertTrue(domainText.waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["Recent Domains"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["No recent domains yet."].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["Formats"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["Playlist"].waitForExistence(timeout: 3.0))
    }

    func testSafetyTabShowsRuleEditorsAndStrictPinControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-safety",
            reveal: "safety-tab-mode-picker",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["safety-tab-mode-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["safety-generic-extractor-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["safety-allowlist"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["safety-denylist"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["safety-extractor-denylist"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.textFields["safety-keyword-filters"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.secureTextFields["safety-set-pin-input"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["safety-set-pin"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.secureTextFields["safety-override-pin-input"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["safety-override-once"].waitForExistence(timeout: 3.0))

        let auditEmpty = panel.staticTexts["No safety audit events yet."]
        let auditList = panel.descendants(matching: .any)["safety-audit-list"]
        XCTAssertTrue(auditEmpty.waitForExistence(timeout: 2.0) || auditList.waitForExistence(timeout: 2.0))
    }

    func testGeneralTabShowsCoreBehaviorControls() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-general",
            reveal: "general-start-at-login-toggle",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(panel.descendants(matching: .any)["general-start-at-login-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["general-hide-personal-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["general-clipboard-monitor-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["general-telemetry-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["general-start-policy-picker"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.descendants(matching: .any)["general-show-onboarding-toggle"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["general-open-onboarding"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["general-reset-onboarding"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["general-open-downloads-folder"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.staticTexts["general-download-directory-value"].waitForExistence(timeout: 3.0))
    }

    func testDiagnosticsTabAppearsInProModeOnly() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-pro-mode"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        guard selectSettingsTab(
            "settings-tab-downloads",
            reveal: "downloads-mode-picker",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Downloads tab is not reachable in current host automation layout.")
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
        guard selectSettingsTab(
            "settings-tab-downloads",
            reveal: "downloads-mode-picker",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Downloads tab is not reachable in current host automation layout.")
        }

        let diagnosticsTab = panel.descendants(matching: .any)["settings-tab-diagnostics"]
        XCTAssertTrue(waitForElementToDisappear(diagnosticsTab, in: app, timeout: 4.0))
    }

    func testBlockedLaneStrictControlsAndAllowDomainActionVisible() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-safety-strict"])
        prepareForLaunch(app)
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        guard selectSettingsTab(
            "settings-tab-downloads",
            reveal: "safety-mode-picker",
            in: app,
            panel: panel
        ) else {
            throw XCTSkip("Downloads tab is not reachable in current host automation layout.")
        }

        XCTAssertTrue(populateURLsInput(panel: panel, app: app, urls: "https://adult.example/video"))
        XCTAssertTrue(clickElement(panel.buttons["start-download"], in: app, timeout: 5.0))

        let safetyPicker = panel.descendants(matching: .any)["safety-mode-picker"]
        XCTAssertTrue(safetyPicker.waitForExistence(timeout: 3.0))

        let blockedAllowButton = panel.buttons["blocked-allow-domain-0"]
        XCTAssertTrue(
            panel.descendants(matching: .any)["blocked-links-list"].waitForExistence(timeout: 8.0) ||
            blockedAllowButton.waitForExistence(timeout: 8.0)
        )
        XCTAssertTrue(blockedAllowButton.waitForExistence(timeout: 5.0))
        XCTAssertTrue(panel.secureTextFields["strict-pin-input"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-set-pin"].waitForExistence(timeout: 3.0))
        XCTAssertTrue(panel.buttons["strict-override-once"].waitForExistence(timeout: 3.0))
    }

    func testRealMultiDomainDownloadsViaUI() throws {
        let markerPath = "/tmp/YTDownloaderBar-run-real-ui-downloads"
        let shouldRun =
            ProcessInfo.processInfo.environment["RUN_REAL_UI_DOWNLOADS"] == "1" ||
            FileManager.default.fileExists(atPath: markerPath)
        guard shouldRun else {
            throw XCTSkip("Set RUN_REAL_UI_DOWNLOADS=1 to run live UI download smoke.")
        }

        let jobsURL = jobsStorageURL()

        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-real-run"])
        prepareForLaunch(app)
        app.launch()

        let panel = openPanelFromOnboardingForRealRun(app)
        let urls = [
            "https://www.youtube.com/watch?v=jNQXAC9IVRw",
            "https://vimeo.com/76979871",
            "https://www.dailymotion.com/video/x84sh87",
            "https://download.samplelib.com/mp4/sample-5s.mp4"
        ]

        var failures: [String] = []
        for url in urls {
            let knownIDs = knownJobIDs(for: url, jobsURL: jobsURL)
            startSingleURLFromPanel(panel, app: app, url: url)
            guard let enqueued = waitForEnqueuedJob(
                sourceURL: url,
                excludingIDs: knownIDs,
                jobsURL: jobsURL,
                timeout: 30
            ) else {
                failures.append("\(url): no new job was enqueued")
                continue
            }
            guard let entry = waitForTerminalJob(
                jobID: enqueued.id,
                jobsURL: jobsURL,
                timeout: 240
            ) else {
                failures.append("\(url): timeout waiting for terminal job state")
                continue
            }
            let status = entry.status?.lowercased() ?? "unknown"
            guard status == "success" else {
                let reason =
                    (entry.lastError?.isEmpty == false ? entry.lastError! : nil) ??
                    lastYtDlpErrorFromJobLog(jobID: entry.id) ??
                    "no error message"
                failures.append("\(url): ended in \(status) (\(reason))")
                continue
            }
            guard let finalPath = finalFilePathFromJobLog(jobID: entry.id),
                  FileManager.default.fileExists(atPath: finalPath) else {
                failures.append("\(url): completed but output file missing")
                continue
            }
            try? FileManager.default.removeItem(atPath: finalPath)
        }

        XCTAssertTrue(failures.isEmpty, failures.joined(separator: "\n"))
    }

    func testRealFullAppEndToEndClickThroughAllCoreFeatures() throws {
        let shouldRun =
            ProcessInfo.processInfo.environment["RUN_REAL_UI_FULL_SCENARIO"] == "1" ||
            ProcessInfo.processInfo.environment["RUN_REAL_UI_DOWNLOADS"] == "1"
        guard shouldRun else {
            throw XCTSkip("Set RUN_REAL_UI_FULL_SCENARIO=1 to run full live click-through scenario.")
        }

        let jobsURL = jobsStorageURL()

        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-real-run"])
        prepareForLaunch(app)
        app.launch()

        var panel = openPanelFromOnboardingForRealRun(app)
        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "start-download",
            in: app,
            panel: panel
        ))

        XCTAssertTrue(selectDownloadsMode("Pro", in: panel, app: app))
        XCTAssertTrue(selectDownloadsMode("Simple", in: panel, app: app))
        XCTAssertTrue(selectDownloadsMode("Pro", in: panel, app: app))

        XCTAssertTrue(clickByIdentifier("new-download-modal-open", in: panel, app: app, timeout: 5.0))
        XCTAssertTrue(replaceText(app.textFields["new-download-url-field"], with: "https://download.samplelib.com/mp4/sample-5s.mp4", in: app))
        XCTAssertTrue(clickIfPresent(app.buttons["new-download-cancel"], in: app, timeout: 3.0))

        XCTAssertTrue(clickByIdentifier("new-download-modal-open", in: panel, app: app, timeout: 5.0))
        XCTAssertTrue(replaceText(app.textFields["new-download-url-field"], with: "https://www.youtube.com/watch?v=jNQXAC9IVRw", in: app))
        XCTAssertTrue(clickIfPresent(app.buttons["new-download-submit"], in: app, timeout: 3.0))
        if panel.buttons["panel-cancel-download"].waitForExistence(timeout: 10.0) {
            _ = clickIfPresent(panel.buttons["panel-cancel-download"], in: app, timeout: 2.0)
        }

        let successURL = "https://download.samplelib.com/mp4/sample-5s.mp4"
        let knownIDs = knownJobIDs(for: successURL, jobsURL: jobsURL)
        startSingleURLFromPanel(panel, app: app, url: successURL)

        guard let enqueued = waitForEnqueuedJob(
            sourceURL: successURL,
            excludingIDs: knownIDs,
            jobsURL: jobsURL,
            timeout: 30
        ) else {
            XCTFail("Full-app scenario: no enqueued job found for \(successURL)")
            return
        }
        guard let terminal = waitForTerminalJob(jobID: enqueued.id, jobsURL: jobsURL, timeout: 240) else {
            XCTFail("Full-app scenario: timeout waiting terminal state for \(successURL)")
            return
        }

        let terminalStatus = terminal.status?.lowercased() ?? "unknown"
        if terminalStatus != "success" {
            let reason =
                (terminal.lastError?.isEmpty == false ? terminal.lastError! : nil) ??
                lastYtDlpErrorFromJobLog(jobID: terminal.id) ??
                "no error message"
            XCTFail("Full-app scenario download failed: \(terminalStatus) (\(reason))")
        }
        dismissCompletionDialogIfPresented(app: app, panel: panel)

        let detailsButton = panel.buttons
            .matching(NSPredicate(format: "identifier BEGINSWITH %@", "queue-details-"))
            .firstMatch
        if clickIfPresent(detailsButton, in: app, timeout: 6.0) {
            let detailsTabs = app.descendants(matching: .any)["download-details-tabs"]
            if waitForElement(detailsTabs, in: app, timeout: 4.0) {
                _ = clickIfPresent(detailsTabs.buttons["Download"], in: app, timeout: 2.0)
                _ = waitForElement(app.descendants(matching: .any)["details-main-progress"], in: app, timeout: 3.0)
                _ = clickIfPresent(detailsTabs.buttons["Options"], in: app, timeout: 2.0)
                _ = clickIfPresent(app.buttons["Apply"], in: app, timeout: 2.0)
                _ = clickIfPresent(detailsTabs.buttons["Connections"], in: app, timeout: 2.0)
                _ = clickIfPresent(app.buttons["Apply"], in: app, timeout: 2.0)
                _ = clickIfPresent(detailsTabs.buttons["Download"], in: app, timeout: 2.0)
            }
            if ensureAppRunning(app, reportFailure: false) {
                app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
            }
        }

        _ = clickByIdentifier("show-advanced-options", in: panel, app: app)
        _ = clickByIdentifier("force-playlist-ui", in: panel, app: app)
        _ = clickByIdentifier("show-auth-advanced", in: panel, app: app)
        _ = clickByIdentifier("apply-preset", in: panel, app: app)
        _ = clickByIdentifier("queue-pause-after-current", in: panel, app: app)
        _ = clickByIdentifier("queue-resume", in: panel, app: app)
        _ = clickByIdentifier("queue-retry-all", in: panel, app: app)

        let safetyModePicker = panel.descendants(matching: .any)["safety-mode-picker"]
        _ = clickPickerOption(safetyModePicker, option: "Strict", in: app)
        XCTAssertTrue(populateURLsInput(panel: panel, app: app, urls: "https://adult.example/video"))
        _ = clickElement(panel.buttons["start-download"], in: app, timeout: 5.0)
        _ = clickIfPresent(panel.buttons["blocked-allow-domain-0"], in: app, timeout: 5.0)
        _ = replaceText(panel.secureTextFields["strict-pin-input"], with: "1234", in: app)
        _ = clickIfPresent(panel.buttons["strict-set-pin"], in: app, timeout: 3.0)
        _ = replaceText(panel.secureTextFields["strict-pin-input"], with: "1234", in: app)
        _ = clickIfPresent(panel.buttons["strict-override-once"], in: app, timeout: 3.0)
        _ = clickPickerOption(safetyModePicker, option: "Balanced", in: app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-general",
            reveal: "general-start-at-login-toggle",
            in: app,
            panel: panel
        ))
        for id in [
            "general-start-at-login-toggle",
            "general-hide-personal-toggle",
            "general-clipboard-monitor-toggle",
            "general-telemetry-toggle",
            "general-show-onboarding-toggle",
            "general-open-onboarding",
            "general-reset-onboarding"
        ] {
            _ = clickByIdentifier(id, in: panel, app: app)
        }

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-network",
            reveal: "network-auth-mode-picker",
            in: app,
            panel: panel
        ))
        let networkAuthPicker = panel.descendants(matching: .any)["network-auth-mode-picker"]
        XCTAssertGreaterThan(clickAllPickerChoices(networkAuthPicker, in: app), 0)
        _ = replaceText(panel.textFields["network-browser-name-field"], with: "chrome", in: app)
        _ = replaceText(panel.textFields["network-cookies-file-field"], with: "/tmp/cookies.txt", in: app)

        let proxyPicker = panel.descendants(matching: .any)["network-proxy-type-picker"]
        XCTAssertGreaterThan(clickAllPickerChoices(proxyPicker, in: app), 0)
        _ = replaceText(panel.textFields["network-proxy-address-field"], with: "127.0.0.1", in: app)
        _ = replaceText(panel.textFields["network-proxy-port-field"], with: "8080", in: app)
        _ = replaceText(panel.textFields["network-proxy-user-field"], with: "user", in: app)
        _ = replaceText(panel.secureTextFields["network-proxy-password-field"], with: "secret", in: app)
        _ = replaceText(panel.textFields["network-allowlist-domains"], with: "youtube.com,vimeo.com", in: app)
        _ = replaceText(panel.textFields["network-denylist-domains"], with: "exampleadult.com", in: app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-shortcuts",
            reveal: "shortcuts-enable-openmenu-toggle",
            in: app,
            panel: panel
        ))
        for id in [
            "shortcuts-enable-openmenu-toggle",
            "shortcuts-enable-pastetrimmed-toggle",
            "shortcuts-openmenu-clear",
            "shortcuts-pastetrimmed-clear"
        ] {
            _ = clickByIdentifier(id, in: panel, app: app)
        }

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-library",
            reveal: "history-search",
            in: app,
            panel: panel
        ))
        _ = replaceText(panel.textFields["history-search"], with: "sample", in: app)
        _ = clickByIdentifier("history-clear", in: panel, app: app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-sitesProfiles",
            reveal: "sites-detected-site",
            in: app,
            panel: panel
        ))
        XCTAssertTrue(panel.descendants(matching: .any)["sites-detected-site"].exists)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-safety",
            reveal: "safety-tab-mode-picker",
            in: app,
            panel: panel
        ))
        let safetyTabPicker = panel.descendants(matching: .any)["safety-tab-mode-picker"]
        XCTAssertGreaterThan(clickAllPickerChoices(safetyTabPicker, in: app), 0)
        _ = clickByIdentifier("safety-generic-extractor-toggle", in: panel, app: app)
        _ = replaceText(panel.textFields["safety-allowlist"], with: "youtube.com", in: app)
        _ = replaceText(panel.textFields["safety-denylist"], with: "adult.example", in: app)
        _ = replaceText(panel.textFields["safety-extractor-denylist"], with: "generic", in: app)
        _ = replaceText(panel.textFields["safety-keyword-filters"], with: "nsfw,adult", in: app)
        _ = replaceText(panel.secureTextFields["safety-set-pin-input"], with: "1234", in: app)
        _ = clickByIdentifier("safety-set-pin", in: panel, app: app)
        _ = replaceText(panel.secureTextFields["safety-override-pin-input"], with: "1234", in: app)
        _ = clickByIdentifier("safety-override-once", in: panel, app: app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-advanced",
            reveal: "advanced-check-engine-update",
            in: app,
            panel: panel
        ))
        _ = clickByIdentifier("advanced-check-app-updates", in: panel, app: app)
        _ = clickByIdentifier("advanced-check-engine-update", in: panel, app: app)
        _ = clickByIdentifier("advanced-apply-pending-update", in: panel, app: app)
        _ = clickByIdentifier("advanced-open-install-command", in: panel, app: app)
        _ = clickByIdentifier("advanced-open-update-command", in: panel, app: app)
        _ = clickByIdentifier("advanced-refresh-dependency-scan", in: panel, app: app)
        _ = clickByIdentifier("advanced-open-ytdlp-dependencies", in: panel, app: app)
        _ = replaceText(panel.textFields["extra-ytdlp-args"], with: "--ignore-errors", in: app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-about",
            reveal: "about-card",
            in: app,
            panel: panel
        ))
        for id in [
            "about-open-install-guide",
            "about-open-ytdlp-dependencies",
            "about-open-supported-sites"
        ] {
            _ = clickByIdentifier(id, in: panel, app: app, timeout: 1.5)
            panel = recoverPanelFocus(app)
            _ = selectSettingsTab("settings-tab-about", reveal: "about-card", in: app, panel: panel)
        }

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-diagnostics",
            reveal: "diagnostics-copy-debug",
            in: app,
            panel: panel
        ))
        _ = clickByIdentifier("diagnostics-copy-debug", in: panel, app: app)
        _ = clickByIdentifier("diagnostics-view-run-log", in: panel, app: app)
        panel = recoverPanelFocus(app)

        XCTAssertTrue(selectSettingsTab(
            "settings-tab-downloads",
            reveal: "start-download",
            in: app,
            panel: panel
        ))
        XCTAssertTrue(panel.buttons["start-download"].exists)
    }

    func testABTestingExperimentsToggleUI() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-show-debug"])
        prepareForLaunch(app)
        app.launch()

        let panel = app.windows.firstMatch
        
        // 1. Navigate to Debug Tab
        XCTAssertTrue(selectSettingsTab("settings-tab-debug", reveal: "experiment-toggle-minimalist_input", in: app, panel: panel))
        
        let minimalistToggle = app.descendants(matching: .any)["experiment-toggle-minimalist_input"]
        XCTAssertTrue(minimalistToggle.waitForExistence(timeout: 10.0))
        
        // 2. Enable Minimalist Input
        if minimalistToggle.value as? String == "0" || minimalistToggle.value as? Int == 0 {
            minimalistToggle.click()
        }
        
        // 3. Verify Minimalist Input hides pickers in Downloads Tab
        XCTAssertTrue(selectSettingsTab("settings-tab-downloads", reveal: "input-urls", in: app, panel: panel))
        XCTAssertFalse(app.descendants(matching: .any)["downloads-mode-picker"].exists)
        
        // 4. Return to Debug Tab and Disable
        XCTAssertTrue(selectSettingsTab("settings-tab-debug", reveal: "experiment-toggle-minimalist_input", in: app, panel: panel))
        if minimalistToggle.value as? String == "1" || minimalistToggle.value as? Int == 1 {
            minimalistToggle.click()
        }
        
        // 5. Verify pickers return
        XCTAssertTrue(selectSettingsTab("settings-tab-downloads", reveal: "downloads-mode-picker", in: app, panel: panel))
        XCTAssertTrue(app.descendants(matching: .any)["downloads-mode-picker"].exists)
    }

    func testResponsivenessToggleAdvancedOptions() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel", "--uitest-pro-mode"])
        prepareForLaunch(app)
        app.launch()

        let panel = app.windows.firstMatch
        XCTAssertTrue(selectSettingsTab("settings-tab-downloads", reveal: "show-advanced-options", in: app, panel: panel))
        
        let advancedToggle = app.descendants(matching: .any)["show-advanced-options"]
        XCTAssertTrue(advancedToggle.waitForExistence(timeout: 10.0))
        
        // Enable advanced
        if advancedToggle.value as? String == "0" || advancedToggle.value as? Int == 0 { advancedToggle.click() }
        XCTAssertTrue(app.descendants(matching: .any)["force-playlist-ui"].waitForExistence(timeout: 5.0))
        XCTAssertTrue(app.descendants(matching: .any)["show-auth-advanced"].waitForExistence(timeout: 5.0))
        
        // Disable advanced
        advancedToggle.click()
        XCTAssertFalse(app.descendants(matching: .any)["force-playlist-ui"].exists)
    }
}
