import XCTest
@testable import YT_Downloader

final class JobFactoryTests: XCTestCase {
    override func tearDown() {
        BatteryDetector.testSetOverride(nil)
        BatteryDetector.testSetProbeOutputProvider(nil)
        BatteryDetector.testSetBypassXCTestDetection(false)
        BatteryDetector.testClearCache()
        super.tearDown()
    }

    func testBatterySaverProfileAppliesConservativeDefaults() {
        var settings = SettingsModel.default()
        settings.performanceProfile = .batterySaver
        settings.concurrentDownloads = 5
        settings.rateLimit = nil
        settings.connectionsCount = 0

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 4)
        XCTAssertEqual(job.concurrentDownloads, 2)
        XCTAssertEqual(job.aria2cConnections, 4)
        XCTAssertEqual(job.rateLimit, "1M")
    }

    func testBatteryOverrideForcesBatteryProfileAcrossPresetChoices() {
        BatteryDetector.testSetOverride(true)
        var settings = SettingsModel.default()
        settings.performanceProfile = .highThroughput
        settings.concurrentDownloads = 4
        settings.rateLimit = nil

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 4)
        XCTAssertEqual(job.concurrentDownloads, 2)
        XCTAssertEqual(job.aria2cConnections, 4)
        XCTAssertEqual(job.rateLimit, "1M")
    }

    func testCustomProfileClampsClassicManagerConnectionOverrides() {
        var settings = SettingsModel.default()
        settings.performanceProfile = .custom
        settings.connectionsCount = 120
        settings.bandwidthLimitKBps = 2500

        let job = JobFactory.makeJob(urls: ["https://example.com/video"], settings: settings)

        XCTAssertEqual(job.fragments, 32)
        XCTAssertEqual(job.aria2cConnections, 16)
        XCTAssertEqual(job.rateLimit, "2500K")
    }

    func testMakeJobCopiesCoreSettingsToJob() {
        var settings = SettingsModel.default()
        settings.mediaType = .audioOnly
        settings.audioFormat = .flac
        settings.outputTemplate = "%(title)s.%(ext)s"
        settings.outputFolder = "/tmp/output"
        settings.hidePersonalInformation = true
        settings.playlistMode = .range
        settings.playlistStart = 3
        settings.playlistEnd = 5

        let job = JobFactory.makeJob(urls: ["https://example.com/list"], settings: settings)

        XCTAssertEqual(job.mediaType, .audioOnly)
        XCTAssertEqual(job.audioFormat, .flac)
        XCTAssertEqual(job.outputTemplate, "%(title)s.%(ext)s")
        XCTAssertEqual(job.outputFolder, "/tmp/output")
        XCTAssertTrue(job.hidePersonalInformation)
        XCTAssertEqual(job.playlistMode, .range)
        XCTAssertEqual(job.playlistStart, 3)
        XCTAssertEqual(job.playlistEnd, 5)
    }

    func testBatteryDetectorUsesInjectedProbeOutputWhenBypassingXCTestDetection() {
        BatteryDetector.testSetBypassXCTestDetection(true)
        BatteryDetector.testSetProbeOutputProvider {
            "Now drawing from 'Battery Power'"
        }

        XCTAssertTrue(BatteryDetector.isOnBattery())
    }

    func testBatteryDetectorProbeProviderFailureFallsBackToFalse() {
        BatteryDetector.testSetBypassXCTestDetection(true)
        BatteryDetector.testSetProbeOutputProvider {
            struct ProbeError: Error {}
            throw ProbeError()
        }

        XCTAssertFalse(BatteryDetector.isOnBattery())
    }

    func testBatteryDetectorCachesInjectedProbeResult() {
        BatteryDetector.testSetBypassXCTestDetection(true)
        var callCount = 0
        BatteryDetector.testSetProbeOutputProvider {
            callCount += 1
            return "Battery Power"
        }

        XCTAssertTrue(BatteryDetector.isOnBattery())
        XCTAssertTrue(BatteryDetector.isOnBattery())
        XCTAssertEqual(callCount, 1)
    }
}
