import Foundation
import Darwin

struct JobFactory {
    static func makeJob(urls: [String], settings: SettingsModel) -> DownloadJob {
        var job = DownloadJob(urls: urls)
        job.mediaType = settings.mediaType
        job.videoQuality = settings.videoQuality
        job.compatibility = settings.compatibility
        job.audioFormat = settings.audioFormat
        job.playlistMode = settings.playlistMode
        job.playlistStart = settings.playlistStart
        job.playlistEnd = settings.playlistEnd
        job.subtitleMode = settings.subtitleMode
        job.subtitleLanguage = settings.subtitleLanguage
        job.embedSubtitles = settings.embedSubtitles
        job.chaptersMode = settings.chaptersMode
        job.liveFromStart = settings.liveFromStart
        job.waitForVideoSeconds = settings.waitForVideoSeconds
        job.authMode = settings.authMode
        job.browserName = settings.browserName
        job.cookiesFilePath = settings.cookiesFilePath
        job.proxyType = settings.proxyType
        job.proxyAddress = settings.proxyAddress
        job.proxyPort = settings.proxyPort
        job.proxyUser = settings.proxyUser
        job.proxyPassword = settings.proxyPassword
        job.outputFolder = settings.outputFolder
        job.outputTemplate = settings.outputTemplate
        job.outputConflictPolicy = settings.outputConflictPolicy
        job.outputRecipe = settings.outputRecipe
        job.customFormatSelector = settings.customFormatSelector
        job.customFormatSort = settings.customFormatSort
        job.customHTTPHeaders = settings.customHTTPHeaders
        job.networkHeaderPolicy = settings.networkHeaderPolicy
        job.embedMetadata = settings.embedMetadata
        job.embedThumbnail = settings.embedThumbnail
        job.extraYtDlpArguments = settings.extraYtDlpArguments
        job.rateLimit = settings.bandwidthLimitKBps > 0 ? "\(settings.bandwidthLimitKBps)K" : settings.rateLimit
        job.fragments = settings.connectionsCount > 0 ? max(1, min(settings.connectionsCount, 8)) : settings.fragments
        job.concurrentDownloads = settings.concurrentDownloads
        job.aria2cConnections = settings.connectionsCount > 0 ? max(1, min(settings.connectionsCount, 8)) : settings.aria2cConnections
        job.lifecycleState = .queued
        job.runInBackground = settings.runInBackground
        job.openFolderWhenDone = settings.openFolderWhenDone
        job.hidePersonalInformation = settings.hidePersonalInformation
        var profiled = applyPerformanceProfile(job: job, profile: settings.performanceProfile)
        // Classic manager numeric overrides are treated as explicit custom mode inputs.
        if settings.performanceProfile == .custom, settings.connectionsCount > 0 {
            profiled.fragments = max(1, min(settings.connectionsCount, 8))
            profiled.aria2cConnections = max(1, min(settings.connectionsCount, 8))
        }
        if settings.performanceProfile == .custom, settings.bandwidthLimitKBps > 0 {
            profiled.rateLimit = "\(settings.bandwidthLimitKBps)K"
        }
        // Enforce concurrency bounds even when migrated settings contain out-of-range values.
        profiled.fragments = max(1, min(profiled.fragments, 8))
        profiled.aria2cConnections = max(1, min(profiled.aria2cConnections, 8))
        profiled.concurrentDownloads = max(1, min(profiled.concurrentDownloads, 4))
        return profiled
    }

    private static func applyPerformanceProfile(job: DownloadJob, profile: PerformanceProfile) -> DownloadJob {
        var updated = job
        let onBattery = BatteryDetector.isOnBattery()
        if onBattery {
            updated.fragments = 4
            updated.concurrentDownloads = min(updated.concurrentDownloads, 2)
            updated.aria2cConnections = min(updated.aria2cConnections, 4)
            if updated.rateLimit == nil { updated.rateLimit = "1M" }
            return updated
        }

        switch profile {
        case .balanced:
            updated.fragments = 4
            updated.concurrentDownloads = max(1, min(updated.concurrentDownloads, 4))
            updated.aria2cConnections = 4
        case .highThroughput:
            updated.fragments = 8
            updated.concurrentDownloads = max(1, min(updated.concurrentDownloads, 4))
            updated.aria2cConnections = 8
        case .batterySaver:
            updated.fragments = 4
            updated.concurrentDownloads = max(1, min(updated.concurrentDownloads, 2))
            updated.aria2cConnections = 4
            if updated.rateLimit == nil { updated.rateLimit = "1M" }
        case .custom:
            break
        }
        return updated
    }
}

struct BatteryDetector {
    private static let probeTimeout: TimeInterval = 1.0
    private static let cacheTTL: TimeInterval = 30.0
    private static var cached: (timestamp: Date, onBattery: Bool)?
    private static let cacheLock = NSLock()

    static func isOnBattery() -> Bool {
        #if DEBUG
        if let override = testOverride {
            return override
        }
        if NSClassFromString("XCTest") != nil && !bypassXCTestDetection {
            return false
        }
        #endif
        cacheLock.lock()
        if let cached, Date().timeIntervalSince(cached.timestamp) < cacheTTL {
            let value = cached.onBattery
            cacheLock.unlock()
            return value
        }
        cacheLock.unlock()

        #if DEBUG
        if let provider = probeOutputProvider {
            do {
                let text = try provider() ?? ""
                let result = text.contains("Battery Power")
                cacheResult(result)
                return result
            } catch {
                cacheResult(false)
                return false
            }
        }
        #endif

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        process.arguments = ["-g", "batt"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            completion.signal()
        }
        do {
            try process.run()
        } catch {
            cacheResult(false)
            return false
        }
        // Close the parent writer so readDataToEndOfFile can observe EOF.
        pipe.fileHandleForWriting.closeFile()

        let timedOut = completion.wait(timeout: .now() + probeTimeout) == .timedOut
        if timedOut {
            process.terminate()
            let terminatedGracefully = completion.wait(timeout: .now() + 0.2) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            if process.isRunning {
                process.waitUntilExit()
            }
            cacheResult(false)
            return false
        }
        process.terminationHandler = nil

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else {
            cacheResult(false)
            return false
        }
        let result = text.contains("Battery Power")
        cacheResult(result)
        return result
    }

    private static func cacheResult(_ value: Bool) {
        cacheLock.lock()
        cached = (Date(), value)
        cacheLock.unlock()
    }

    #if DEBUG
    private static var bypassXCTestDetection = false
    private static var probeOutputProvider: (() throws -> String?)?
    private static var testOverride: Bool?

    static func testSetBypassXCTestDetection(_ value: Bool) {
        bypassXCTestDetection = value
    }

    static func testSetProbeOutputProvider(_ provider: (() throws -> String?)?) {
        probeOutputProvider = provider
    }

    static func testSetOverride(_ value: Bool?) {
        testOverride = value
    }

    static func testClearCache() {
        cacheLock.lock()
        cached = nil
        cacheLock.unlock()
    }
    #endif
}
