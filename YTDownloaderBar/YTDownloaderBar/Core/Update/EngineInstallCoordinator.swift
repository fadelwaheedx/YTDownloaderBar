import Foundation
import Darwin

struct EngineInstallResult {
    let binaryURL: URL
    let previousBinaryURL: URL?
}

enum EngineInstallError: Error {
    case writeFailed
    case chmodFailed
    case quarantineRemovalFailed
    case promoteFailed
    case rollbackUnavailable
    case healthCheckFailed
}

final class EngineInstallCoordinator {
    private let fileManager: FileManager
    private let appSupportURL: URL
    private let removeQuarantineAttribute: (URL) -> Bool

    init(
        fileManager: FileManager = .default,
        appSupportURL: URL? = nil,
        removeQuarantineAttribute: @escaping (URL) -> Bool = EngineInstallCoordinator.defaultQuarantineAttributeRemover
    ) {
        self.fileManager = fileManager
        self.appSupportURL = appSupportURL ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
        self.removeQuarantineAttribute = removeQuarantineAttribute
    }

    func enginesDirectory(for channel: EngineChannel) -> URL {
        _ = channel
        return appSupportURL
            .appendingPathComponent("tools", isDirectory: true)
            .appendingPathComponent("yt-dlp", isDirectory: true)
    }

    func activeBinaryURL(for channel: EngineChannel) -> URL {
        enginesDirectory(for: channel).appendingPathComponent("yt-dlp")
    }

    func previousBinaryURL(for channel: EngineChannel) -> URL {
        enginesDirectory(for: channel).appendingPathComponent("yt-dlp.prev")
    }

    func install(downloadedBinaryData: Data, channel: EngineChannel) throws -> EngineInstallResult {
        let dir = enginesDirectory(for: channel)
        try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)

        let newURL = dir.appendingPathComponent("yt-dlp.new")
        let activeURL = activeBinaryURL(for: channel)
        let prevURL = previousBinaryURL(for: channel)

        do {
            try downloadedBinaryData.write(to: newURL, options: .atomic)
        } catch {
            throw EngineInstallError.writeFailed
        }

        do {
            try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: newURL.path)
        } catch {
            throw EngineInstallError.chmodFailed
        }
        guard removeQuarantineAttribute(newURL) else {
            try? fileManager.removeItem(at: newURL)
            throw EngineInstallError.quarantineRemovalFailed
        }

        var previousExisted = false
        if fileManager.fileExists(atPath: activeURL.path) {
            previousExisted = true
            try? fileManager.removeItem(at: prevURL)
            do {
                try fileManager.moveItem(at: activeURL, to: prevURL)
            } catch {
                throw EngineInstallError.promoteFailed
            }
        }

        do {
            try? fileManager.removeItem(at: activeURL)
            try fileManager.moveItem(at: newURL, to: activeURL)
        } catch {
            if previousExisted {
                try? fileManager.moveItem(at: prevURL, to: activeURL)
            }
            throw EngineInstallError.promoteFailed
        }

        return EngineInstallResult(binaryURL: activeURL, previousBinaryURL: previousExisted ? prevURL : nil)
    }

    func rollback(channel: EngineChannel) throws {
        let activeURL = activeBinaryURL(for: channel)
        let prevURL = previousBinaryURL(for: channel)
        guard fileManager.fileExists(atPath: prevURL.path) else {
            throw EngineInstallError.rollbackUnavailable
        }
        try? fileManager.removeItem(at: activeURL)
        try fileManager.moveItem(at: prevURL, to: activeURL)
    }

    func performHealthCheck(binaryURL: URL, smokeURL: URL = URL(string: "https://www.youtube.com/watch?v=0X-b60JjHU8")!) -> Bool {
        guard runBinary(binaryURL: binaryURL, arguments: ["--version"], timeout: 8) == 0 else {
            return false
        }
        let simulateStatus = runBinary(
            binaryURL: binaryURL,
            arguments: ["--simulate", "--ignore-config", smokeURL.absoluteString],
            timeout: 20
        )
        if simulateStatus == 0 {
            return true
        }
        // Network conditions can make the smoke URL probe flaky; fall back to a local capability check.
        return runBinary(binaryURL: binaryURL, arguments: ["--list-extractors"], timeout: 8) == 0
    }

    private func runBinary(binaryURL: URL, arguments: [String], timeout: TimeInterval) -> Int32 {
        let process = Process()
        process.executableURL = binaryURL
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            completion.signal()
        }
        do {
            try process.run()
        } catch {
            return -1
        }

        let timedOut = completion.wait(timeout: .now() + timeout) == .timedOut
        if timedOut {
            if process.isRunning {
                process.terminate()
            }
            let terminatedGracefully = completion.wait(timeout: .now() + 0.2) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = completion.wait(timeout: .now() + 0.2)
            }
        }
        process.terminationHandler = nil
        if process.isRunning {
            process.waitUntilExit()
        }
        return process.terminationStatus
    }

    private static func defaultQuarantineAttributeRemover(at url: URL) -> Bool {
        let result: Int32 = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return -1 }
            return removexattr(path, "com.apple.quarantine", 0)
        }
        if result == 0 {
            return true
        }
        return errno == ENOATTR
    }
}
