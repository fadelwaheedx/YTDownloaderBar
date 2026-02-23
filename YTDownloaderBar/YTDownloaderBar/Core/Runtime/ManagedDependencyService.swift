import Foundation
import Darwin

enum ManagedDependencyOperationMode: Equatable {
    case missingOnly
    case updateAll
}

enum ManagedDependencyIdentifier: String, CaseIterable, Equatable {
    case ytDlp = "yt-dlp"
    case ffmpeg = "ffmpeg"
    case ffprobe = "ffprobe"
    case deno = "deno"
    case node = "node"
    case aria2c = "aria2c"
    case atomicParsley = "AtomicParsley"

    var displayName: String { rawValue }
}

enum ManagedDependencyResultStatus: Equatable {
    case installed
    case updated
    case skippedAlreadyPresent
    case unavailableInBundle
    case failed(reason: String)
}

struct ManagedDependencyResult: Equatable {
    let dependency: ManagedDependencyIdentifier
    let status: ManagedDependencyResultStatus
    let destinationURL: URL?
}

struct ManagedDependencyOperationReport: Equatable {
    let mode: ManagedDependencyOperationMode
    let results: [ManagedDependencyResult]

    var installedDependencies: [ManagedDependencyIdentifier] {
        results.compactMap { $0.status == .installed ? $0.dependency : nil }
    }

    var updatedDependencies: [ManagedDependencyIdentifier] {
        results.compactMap { $0.status == .updated ? $0.dependency : nil }
    }

    var skippedDependencies: [ManagedDependencyIdentifier] {
        results.compactMap { $0.status == .skippedAlreadyPresent ? $0.dependency : nil }
    }

    var unavailableDependencies: [ManagedDependencyIdentifier] {
        results.compactMap { $0.status == .unavailableInBundle ? $0.dependency : nil }
    }

    var failedDependencies: [(ManagedDependencyIdentifier, String)] {
        results.compactMap { result in
            if case .failed(let reason) = result.status {
                return (result.dependency, reason)
            }
            return nil
        }
    }
}

protocol ManagedDependencyServicing: Sendable {
    func installMissing(channel: EngineChannel) -> ManagedDependencyOperationReport
    func updateAll(channel: EngineChannel) -> ManagedDependencyOperationReport
}

final class ManagedDependencyService: ManagedDependencyServicing, @unchecked Sendable {
    private let fileManager: FileManager
    private let runtimeManager: DependencyRuntimeManager
    private let engineInstallCoordinator: EngineInstallCoordinator
    private let bundleBinURL: URL?
    private let removeQuarantineAttribute: (URL) -> Bool

    init(
        fileManager: FileManager = .default,
        runtimeManager: DependencyRuntimeManager = DependencyRuntimeManager(),
        engineInstallCoordinator: EngineInstallCoordinator = EngineInstallCoordinator(),
        bundleBinURL: URL? = Bundle.main.resourceURL?.appendingPathComponent("bin", isDirectory: true),
        removeQuarantineAttribute: @escaping (URL) -> Bool = ManagedDependencyService.defaultQuarantineAttributeRemover
    ) {
        self.fileManager = fileManager
        self.runtimeManager = runtimeManager
        self.engineInstallCoordinator = engineInstallCoordinator
        self.bundleBinURL = bundleBinURL
        self.removeQuarantineAttribute = removeQuarantineAttribute
    }

    func installMissing(channel: EngineChannel) -> ManagedDependencyOperationReport {
        runOperation(mode: .missingOnly, channel: channel)
    }

    func updateAll(channel: EngineChannel) -> ManagedDependencyOperationReport {
        runOperation(mode: .updateAll, channel: channel)
    }

    private func runOperation(mode: ManagedDependencyOperationMode, channel: EngineChannel) -> ManagedDependencyOperationReport {
        var results: [ManagedDependencyResult] = []
        results.append(installBundledEngine(mode: mode, channel: channel))

        for (dependency, runtimeTool) in runtimeDependencies {
            results.append(installRuntimeDependency(dependency, runtimeTool: runtimeTool, mode: mode))
        }

        return ManagedDependencyOperationReport(mode: mode, results: results)
    }

    private var runtimeDependencies: [(ManagedDependencyIdentifier, RuntimeDependencyTool)] {
        [
            (.ffmpeg, .ffmpeg),
            (.ffprobe, .ffprobe),
            (.deno, .deno),
            (.node, .node),
            (.aria2c, .aria2c),
            (.atomicParsley, .atomicParsley),
        ]
    }

    private func installBundledEngine(mode: ManagedDependencyOperationMode, channel: EngineChannel) -> ManagedDependencyResult {
        let activeURL = engineInstallCoordinator.activeBinaryURL(for: channel)
        if mode == .missingOnly, fileManager.isExecutableFile(atPath: activeURL.path) {
            return ManagedDependencyResult(dependency: .ytDlp, status: .skippedAlreadyPresent, destinationURL: activeURL)
        }

        guard let sourceURL = bundledExecutableURL(named: "yt-dlp") else {
            return ManagedDependencyResult(dependency: .ytDlp, status: .unavailableInBundle, destinationURL: nil)
        }

        let hadExisting = fileManager.isExecutableFile(atPath: activeURL.path)
        do {
            let data = try Data(contentsOf: sourceURL)
            let installResult = try engineInstallCoordinator.install(downloadedBinaryData: data, channel: channel)
            guard verifyExecutable(at: installResult.binaryURL, arguments: ["--version"]) else {
                if installResult.previousBinaryURL != nil {
                    try? engineInstallCoordinator.rollback(channel: channel)
                } else {
                    try? fileManager.removeItem(at: installResult.binaryURL)
                }
                return ManagedDependencyResult(
                    dependency: .ytDlp,
                    status: .failed(reason: "yt-dlp --version verification failed"),
                    destinationURL: installResult.binaryURL
                )
            }

            return ManagedDependencyResult(
                dependency: .ytDlp,
                status: hadExisting ? .updated : .installed,
                destinationURL: installResult.binaryURL
            )
        } catch {
            return ManagedDependencyResult(
                dependency: .ytDlp,
                status: .failed(reason: error.localizedDescription),
                destinationURL: activeURL
            )
        }
    }

    private func installRuntimeDependency(
        _ dependency: ManagedDependencyIdentifier,
        runtimeTool: RuntimeDependencyTool,
        mode: ManagedDependencyOperationMode
    ) -> ManagedDependencyResult {
        if mode == .missingOnly, runtimeManager.managedBinaryURL(for: runtimeTool) != nil {
            return ManagedDependencyResult(
                dependency: dependency,
                status: .skippedAlreadyPresent,
                destinationURL: runtimeManager.managedBinaryURL(for: runtimeTool)
            )
        }

        guard let sourceURL = runtimeManager.bundledBinaryURL(for: runtimeTool) else {
            return ManagedDependencyResult(dependency: dependency, status: .unavailableInBundle, destinationURL: nil)
        }

        let destinationDirectory = runtimeManager
            .managedToolDirectory(for: runtimeTool)
            .appendingPathComponent("current", isDirectory: true)
        let executableName = runtimeTool.executableNames.first ?? sourceURL.lastPathComponent
        let destinationURL = destinationDirectory.appendingPathComponent(executableName)
        let hadExisting = fileManager.isExecutableFile(atPath: destinationURL.path)

        do {
            try installExecutableAtomically(from: sourceURL, to: destinationURL, verifyArguments: ["--version"])
            if dependency == .node {
                try installNodeSidecarExecutables(sourceNodeURL: sourceURL, destinationDirectory: destinationDirectory)
            }
            return ManagedDependencyResult(
                dependency: dependency,
                status: hadExisting ? .updated : .installed,
                destinationURL: destinationURL
            )
        } catch {
            return ManagedDependencyResult(
                dependency: dependency,
                status: .failed(reason: error.localizedDescription),
                destinationURL: destinationURL
            )
        }
    }

    private func installNodeSidecarExecutables(sourceNodeURL: URL, destinationDirectory: URL) throws {
        let sourceDirectory = sourceNodeURL.deletingLastPathComponent()
        let verificationEnvironment = sidecarVerificationEnvironment(nodeDirectory: destinationDirectory)
        for sidecar in ["npm", "npx", "corepack"] {
            let source = sourceDirectory.appendingPathComponent(sidecar)
            guard fileManager.isExecutableFile(atPath: source.path) else { continue }
            let destination = destinationDirectory.appendingPathComponent(sidecar)
            try installExecutableAtomically(
                from: source,
                to: destination,
                verifyArguments: ["--version"],
                verificationEnvironment: verificationEnvironment
            )
        }
    }

    private func installExecutableAtomically(
        from sourceURL: URL,
        to destinationURL: URL,
        verifyArguments: [String],
        verificationEnvironment: [String: String]? = nil
    ) throws {
        try fileManager.createDirectory(at: destinationURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let stagingURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(destinationURL.lastPathComponent + ".new")
        let backupURL = destinationURL.deletingLastPathComponent()
            .appendingPathComponent(destinationURL.lastPathComponent + ".prev")

        try? fileManager.removeItem(at: stagingURL)
        try fileManager.copyItem(at: sourceURL, to: stagingURL)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: stagingURL.path)
        guard removeQuarantineAttribute(stagingURL) else {
            try? fileManager.removeItem(at: stagingURL)
            throw NSError(domain: "ManagedDependencyService", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to remove quarantine attribute for \(destinationURL.lastPathComponent)"])
        }

        var backedUp = false
        if fileManager.fileExists(atPath: destinationURL.path) {
            try? fileManager.removeItem(at: backupURL)
            try fileManager.moveItem(at: destinationURL, to: backupURL)
            backedUp = true
        }

        do {
            try fileManager.moveItem(at: stagingURL, to: destinationURL)
        } catch {
            if backedUp {
                try? fileManager.moveItem(at: backupURL, to: destinationURL)
            }
            throw error
        }

        guard verifyExecutable(
            at: destinationURL,
            arguments: verifyArguments,
            environment: verificationEnvironment
        ) else {
            try? fileManager.removeItem(at: destinationURL)
            if backedUp {
                try? fileManager.moveItem(at: backupURL, to: destinationURL)
            }
            throw NSError(domain: "ManagedDependencyService", code: 3, userInfo: [NSLocalizedDescriptionKey: "\(destinationURL.lastPathComponent) verification failed"])
        }

        if backedUp {
            try? fileManager.removeItem(at: backupURL)
        }
    }

    private func bundledExecutableURL(named executableName: String) -> URL? {
        guard let bundleBinURL else { return nil }
        let candidate = bundleBinURL.appendingPathComponent(executableName)
        return fileManager.isExecutableFile(atPath: candidate.path) ? candidate : nil
    }

    private func verifyExecutable(
        at executableURL: URL,
        arguments: [String],
        timeout: TimeInterval = 8,
        environment: [String: String]? = nil
    ) -> Bool {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        if let environment {
            process.environment = environment
        }
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completion.signal() }

        do {
            try process.run()
        } catch {
            return false
        }

        let timedOut = completion.wait(timeout: .now() + timeout) == .timedOut
        if timedOut {
            if process.isRunning { process.terminate() }
            let terminated = completion.wait(timeout: .now() + 0.2) != .timedOut
            if !terminated, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = completion.wait(timeout: .now() + 0.2)
            }
        }
        process.terminationHandler = nil
        if process.isRunning {
            process.waitUntilExit()
        }
        return process.terminationStatus == 0
    }

    private func sidecarVerificationEnvironment(nodeDirectory: URL) -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        let fallbackPath = "/usr/bin:/bin:/usr/sbin:/sbin"
        let existingPath = environment["PATH"] ?? fallbackPath
        if existingPath.split(separator: ":").map(String.init).contains(nodeDirectory.path) {
            environment["PATH"] = existingPath
        } else {
            environment["PATH"] = "\(nodeDirectory.path):\(existingPath)"
        }
        return environment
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
