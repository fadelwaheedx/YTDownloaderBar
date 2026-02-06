import XCTest
import AppKit

final class YTDownloaderBarUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func openPanel(_ app: XCUIApplication) {
        let panel = app.windows["YT Downloader"]
        if panel.waitForExistence(timeout: 1.0) {
            return
        }

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5.0))
        for _ in 0..<3 {
            statusItem.rightClick()
            let menuItem = app.menuItems["Open Panel…"]
            if menuItem.waitForExistence(timeout: 2.0) {
                menuItem.click()
                if panel.waitForExistence(timeout: 4.0) {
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
                if panel.waitForExistence(timeout: 4.0) {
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
            if panel.waitForExistence(timeout: 4.0) {
                return
            }
        }

        XCTFail("Could not open panel")
    }

    private func enterURLsAndStart(_ app: XCUIApplication, urls: String) {
        let panel = app.windows["YT Downloader"]
        let input = panel.textViews["input-urls"]
        XCTAssertTrue(input.waitForExistence(timeout: 3.0))
        input.click()
        input.typeKey("a", modifierFlags: .command)
        input.typeKey(XCUIKeyboardKey.delete.rawValue, modifierFlags: [])
        input.typeText(urls)

        let startButton = panel.buttons["start-download"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 3.0))
        startButton.click()
    }

    private func handleInvalidURLAlert(_ app: XCUIApplication, actionButton: String) {
        let actionIdentifier = actionButton == "Continue" ? "action-button-1" : "action-button-2"
        let identifiedButton = app.buttons[actionIdentifier]
        if identifiedButton.waitForExistence(timeout: 3.0) {
            identifiedButton.click()
            return
        }

        let dialogButton = app.dialogs
            .descendants(matching: .button)
            .matching(NSPredicate(format: "label == %@", actionButton))
            .firstMatch
        if dialogButton.waitForExistence(timeout: 3.0) {
            dialogButton.click()
            return
        }

        let sheet = app.sheets.containing(.staticText, identifier: "Some URLs look invalid").firstMatch
        if sheet.waitForExistence(timeout: 3.0) {
            let button = sheet.descendants(matching: .button)
                .matching(NSPredicate(format: "label == %@", actionButton))
                .firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 2.0), "Could not find alert button '\(actionButton)' in sheet")
            button.click()
            return
        }

        XCTFail("Could not find invalid URL alert button '\(actionButton)'")
    }

    private func openPopover(_ app: XCUIApplication) {
        let statusText = app.staticTexts["status-text"]
        if statusText.exists {
            return
        }
        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5.0))
        for _ in 0..<3 {
            statusItem.click()
            if statusText.waitForExistence(timeout: 1.5) {
                return
            }
        }
        XCTFail("Could not open popover")
    }

    func testLaunchesAndShowsStatusItem() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--uitest")
        app.launch()

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5.0))
    }

    func testOpenPanelFromMenu() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        app.launch()

        openPanel(app)

        let panel = app.windows["YT Downloader"]
        let input = panel.textViews["input-urls"]
        XCTAssertTrue(input.exists)
    }

    func testPopoverOpenClose() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--uitest")
        app.launch()

        let statusItem = app.statusItems["yt-downloader-status-item"]
        XCTAssertTrue(statusItem.waitForExistence(timeout: 5.0))

        statusItem.click()
        XCTAssertTrue(app.staticTexts["status-text"].waitForExistence(timeout: 3.0))

        statusItem.click()
        XCTAssertFalse(app.staticTexts["status-text"].waitForExistence(timeout: 1.0))
    }

    func testInstallBannerBehavior() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-missing-tools"])
        app.launch()

        openPopover(app)

        let installMissing = app.buttons["Install Missing"]
        let openCommand = app.buttons["Open Command…"]
        XCTAssertTrue(
            installMissing.waitForExistence(timeout: 2.0) || openCommand.waitForExistence(timeout: 2.0),
            "Missing-tools actions were not shown"
        )
    }

    func testInstallBannerHiddenWhenToolsPresent() throws {
        let app = XCUIApplication()
        app.launchArguments.append("--uitest")
        app.launch()

        openPopover(app)

        XCTAssertFalse(app.buttons["Install Missing"].waitForExistence(timeout: 1.5))
        XCTAssertFalse(app.buttons["Open Command…"].waitForExistence(timeout: 1.5))
    }

    func testInstallLogMenuItemVisible() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-reset-onboarding"])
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
        app.launch()

        let onboardingTitle = app.staticTexts["onboarding-title"]
        XCTAssertTrue(onboardingTitle.waitForExistence(timeout: 5.0))
    }

    func testRunCancelWorkflow() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "https://example.com")

        let statusItem = app.statusItems["yt-downloader-status-item"]
        statusItem.click()
        let statusText = app.staticTexts["status-text"]
        XCTAssertTrue(statusText.waitForExistence(timeout: 3.0))

        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        } else {
            let finished = statusText.label.contains("Success") || statusText.label.contains("Error") || statusText.label.contains("Canceled")
            XCTAssertTrue(finished, "Expected cancel button or completed state")
        }
    }

    func testMenuStateTransitionsFromStartToStop() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        app.launch()

        openPopover(app)
        XCTAssertFalse(app.buttons["cancel-download"].waitForExistence(timeout: 1.5))
        app.statusItems["yt-downloader-status-item"].click()

        openPanel(app)
        enterURLsAndStart(app, urls: "https://example.com/slow-item")

        openPopover(app)
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
            XCTAssertFalse(cancelButton.waitForExistence(timeout: 1.5))
        }
    }

    func testInvalidURLReenterKeepsAppIdle() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "notaurl https://example.com")
        handleInvalidURLAlert(app, actionButton: "Re-enter")

        openPopover(app)
        XCTAssertFalse(app.buttons["cancel-download"].waitForExistence(timeout: 1.5))

        let statusItem = app.statusItems["yt-downloader-status-item"]
        statusItem.click()
    }

    func testInvalidURLContinueStartsRun() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        app.launch()

        openPanel(app)
        enterURLsAndStart(app, urls: "notaurl https://example.com")
        handleInvalidURLAlert(app, actionButton: "Continue")

        openPopover(app)
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        } else {
            let statusText = app.staticTexts["status-text"]
            XCTAssertTrue(statusText.waitForExistence(timeout: 2.0))
            let finished = statusText.label.contains("Success") || statusText.label.contains("Error") || statusText.label.contains("Canceled")
            XCTAssertTrue(finished, "Expected cancel button or completed state")
        }
    }

    func testPasteFromClipboardStartsRun() throws {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("https://example.com", forType: .string)

        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-slow-run", "--uitest-open-panel"])
        app.launch()

        openPanel(app)
        let panel = app.windows["YT Downloader"]
        let pasteButton = panel.buttons["Paste from Clipboard"]
        XCTAssertTrue(pasteButton.waitForExistence(timeout: 3.0))
        pasteButton.click()
        panel.buttons["start-download"].click()

        openPopover(app)
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        } else {
            let statusText = app.staticTexts["status-text"]
            XCTAssertTrue(statusText.waitForExistence(timeout: 2.0))
            let finished = statusText.label.contains("Success") || statusText.label.contains("Error") || statusText.label.contains("Canceled")
            XCTAssertTrue(finished, "Expected cancel button or completed state")
        }
    }

    func testEmptyInputStartKeepsIdle() throws {
        let app = XCUIApplication()
        app.launchArguments.append(contentsOf: ["--uitest", "--uitest-open-panel"])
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
        app.launch()

        let onboardingContinue = app.buttons["onboarding-continue"]
        if onboardingContinue.waitForExistence(timeout: 3.0) {
            onboardingContinue.click()
        }

        openPanel(app)
        enterURLsAndStart(app, urls: "https://example.com")

        let statusItem = app.statusItems["yt-downloader-status-item"]
        openPopover(app)
        let cancelButton = app.buttons["cancel-download"]
        if cancelButton.waitForExistence(timeout: 3.0) {
            cancelButton.click()
        }
        statusItem.click()
    }
}
