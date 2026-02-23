import XCTest
@testable import YT_Downloader

@available(macOS 14.0, *)
final class DownloaderIntentsTests: XCTestCase {
    override func setUp() {
        super.setUp()
        resetBus()
    }

    override func tearDown() {
        resetBus()
        super.tearDown()
    }

    private func resetBus() {
        let bus = AppCommandBus.shared
        bus.startDownloadFromClipboard = nil
        bus.openPanel = nil
        bus.installMissingTools = nil
        bus.runUpdateAll = nil
        bus.startDownloadWithURL = nil
        bus.runRecoveryAction = nil
        bus.readMenuBarStatus = nil
        bus.copyDebugInfo = nil
        bus.applyLocalRecommendation = nil
        bus.readLocalRecommendation = nil
    }

    func testDownloadFromClipboardIntentDispatches() async throws {
        let exp = expectation(description: "clipboard")
        AppCommandBus.shared.startDownloadFromClipboard = {
            exp.fulfill()
        }

        _ = try await DownloadFromClipboardIntent().perform()

        await fulfillment(of: [exp], timeout: 1.0)
    }

    func testOpenPanelIntentDispatches() async throws {
        let exp = expectation(description: "open-panel")
        AppCommandBus.shared.openPanel = {
            exp.fulfill()
        }

        _ = try await OpenPanelIntent().perform()

        await fulfillment(of: [exp], timeout: 1.0)
    }

    func testInstallMissingToolsIntentDispatches() async throws {
        let exp = expectation(description: "install-tools")
        AppCommandBus.shared.installMissingTools = {
            exp.fulfill()
        }

        _ = try await InstallMissingToolsIntent().perform()

        await fulfillment(of: [exp], timeout: 1.0)
    }

    func testUpdateAllIntentDispatches() async throws {
        let exp = expectation(description: "update-all")
        AppCommandBus.shared.runUpdateAll = {
            exp.fulfill()
        }

        _ = try await UpdateAllIntent().perform()

        await fulfillment(of: [exp], timeout: 1.0)
    }

    func testStartDownloadIntentValidatesAndDispatchesURL() async throws {
        let exp = expectation(description: "start-url")
        var capturedURL: String?
        AppCommandBus.shared.startDownloadWithURL = { value in
            capturedURL = value
            exp.fulfill()
        }

        var intent = StartDownloadIntent()
        intent.url = " https://example.com/video?id=123 "
        _ = try await intent.perform()

        await fulfillment(of: [exp], timeout: 1.0)
        XCTAssertEqual(capturedURL, "https://example.com/video?id=123")
    }

    func testStartDownloadIntentRejectsInvalidURL() async {
        var intent = StartDownloadIntent()
        intent.url = "ftp://example.com/file"

        do {
            _ = try await intent.perform()
            XCTFail("Expected invalid URL error")
        } catch {
            XCTAssertTrue(error.localizedDescription.localizedCaseInsensitiveContains("valid http or https"))
        }
    }

    func testRecoverDownloaderIntentInvokesRecoveryAndStatusRead() async throws {
        var recoveryRuns = 0
        var statusReads = 0
        AppCommandBus.shared.runRecoveryAction = {
            recoveryRuns += 1
            return true
        }
        AppCommandBus.shared.readMenuBarStatus = {
            statusReads += 1
            return "Idle"
        }

        _ = try await RecoverDownloaderIntent().perform()

        XCTAssertEqual(recoveryRuns, 1)
        XCTAssertGreaterThanOrEqual(statusReads, 2)
    }

    func testGetDownloaderStatusIntentReadsStatus() async throws {
        var statusReads = 0
        AppCommandBus.shared.readMenuBarStatus = {
            statusReads += 1
            return "Queue 1 pending"
        }

        _ = try await GetDownloaderStatusIntent().perform()

        XCTAssertEqual(statusReads, 1)
    }

    func testApplyLocalRecommendationIntentInvokesAction() async throws {
        var applyCalls = 0
        AppCommandBus.shared.applyLocalRecommendation = {
            applyCalls += 1
            return true
        }

        _ = try await ApplyLocalRecommendationIntent().perform()

        XCTAssertEqual(applyCalls, 1)
    }

    func testGetLocalRecommendationIntentReadsSummary() async throws {
        var summaryReads = 0
        AppCommandBus.shared.readLocalRecommendation = {
            summaryReads += 1
            return "Suggested Balanced"
        }

        _ = try await GetLocalRecommendationIntent().perform()

        XCTAssertEqual(summaryReads, 1)
    }

    func testCopyDebugInfoIntentDispatches() async throws {
        let exp = expectation(description: "copy-debug")
        AppCommandBus.shared.copyDebugInfo = {
            exp.fulfill()
        }

        _ = try await CopyDebugInfoIntent().perform()

        await fulfillment(of: [exp], timeout: 1.0)
    }
}
