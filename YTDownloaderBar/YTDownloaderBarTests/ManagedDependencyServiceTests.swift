import XCTest
import Darwin
@testable import YT_Downloader

final class ManagedDependencyServiceTests: XCTestCase {
    private let fileManager = FileManager.default

    func testInstallMissingCopiesBundledDependenciesIntoManagedLocations() throws {
        let context = try makeContext()
        try writeExecutable(named: "yt-dlp", in: context.bundleBin, body: "#!/bin/sh\nif [ \"$1\" = \"--version\" ]; then echo 2026.01.01; fi\nexit 0\n")
        try writeExecutable(named: "ffmpeg", in: context.bundleBin)
        try writeExecutable(named: "ffprobe", in: context.bundleBin)
        try writeExecutable(named: "deno", in: context.bundleBin)
        try writeExecutable(named: "node", in: context.bundleBin)
        try writeExecutable(named: "aria2c", in: context.bundleBin)
        try writeExecutable(named: "AtomicParsley", in: context.bundleBin)
        try writeExecutable(named: "npm", in: context.bundleBin)
        try writeExecutable(named: "npx", in: context.bundleBin)

        let service = makeService(context: context)
        let report = service.installMissing(channel: .stable)

        XCTAssertTrue(report.failedDependencies.isEmpty)
        XCTAssertTrue(report.unavailableDependencies.isEmpty)
        XCTAssertTrue(report.installedDependencies.contains(.ytDlp))
        XCTAssertTrue(report.installedDependencies.contains(.ffmpeg))
        XCTAssertTrue(report.installedDependencies.contains(.ffprobe))
        XCTAssertTrue(report.installedDependencies.contains(.deno))
        XCTAssertTrue(report.installedDependencies.contains(.node))
        XCTAssertTrue(report.installedDependencies.contains(.aria2c))
        XCTAssertTrue(report.installedDependencies.contains(.atomicParsley))

        let engineURL = context.appSupport
            .appendingPathComponent("tools/yt-dlp/yt-dlp")
        let ffmpegURL = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/ffmpeg/current/ffmpeg")
        let nodeURL = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/node/current/node")
        let npmURL = nodeURL.deletingLastPathComponent().appendingPathComponent("npm")

        XCTAssertTrue(fileManager.isExecutableFile(atPath: engineURL.path))
        XCTAssertTrue(fileManager.isExecutableFile(atPath: ffmpegURL.path))
        XCTAssertTrue(fileManager.isExecutableFile(atPath: nodeURL.path))
        XCTAssertTrue(fileManager.isExecutableFile(atPath: npmURL.path))
    }

    func testInstallMissingSkipsExistingManagedDependencies() throws {
        let context = try makeContext()
        try writeExecutable(named: "yt-dlp", in: context.bundleBin)
        try writeExecutable(named: "ffmpeg", in: context.bundleBin)
        try writeExecutable(named: "ffprobe", in: context.bundleBin)
        try writeExecutable(named: "deno", in: context.bundleBin)
        try writeExecutable(named: "node", in: context.bundleBin)
        try writeExecutable(named: "aria2c", in: context.bundleBin)
        try writeExecutable(named: "AtomicParsley", in: context.bundleBin)

        let service = makeService(context: context)
        _ = service.installMissing(channel: .stable)

        let second = service.installMissing(channel: .stable)
        XCTAssertTrue(second.failedDependencies.isEmpty)

        let skipped = Set(second.skippedDependencies)
        XCTAssertTrue(skipped.contains(.ytDlp))
        XCTAssertTrue(skipped.contains(.ffmpeg))
        XCTAssertTrue(skipped.contains(.ffprobe))
        XCTAssertTrue(skipped.contains(.deno))
        XCTAssertTrue(skipped.contains(.node))
        XCTAssertTrue(skipped.contains(.aria2c))
        XCTAssertTrue(skipped.contains(.atomicParsley))
    }

    func testUpdateAllReportsUnavailableDependenciesWhenBundleIsIncomplete() throws {
        let context = try makeContext()
        try writeExecutable(named: "yt-dlp", in: context.bundleBin)
        try writeExecutable(named: "ffmpeg", in: context.bundleBin)

        let service = makeService(context: context)
        let report = service.updateAll(channel: .stable)

        XCTAssertTrue(report.installedDependencies.contains(.ytDlp) || report.updatedDependencies.contains(.ytDlp))
        XCTAssertTrue(report.installedDependencies.contains(.ffmpeg) || report.updatedDependencies.contains(.ffmpeg))
        XCTAssertTrue(report.unavailableDependencies.contains(.deno))
        XCTAssertTrue(report.unavailableDependencies.contains(.node))
        XCTAssertTrue(report.unavailableDependencies.contains(.ffprobe))
        XCTAssertTrue(report.unavailableDependencies.contains(.aria2c))
        XCTAssertTrue(report.unavailableDependencies.contains(.atomicParsley))
    }

    func testInstallMissingVerifiesNodeSidecarsUsingManagedNodePath() throws {
        let context = try makeContext()
        let isolatedPath = context.root.appendingPathComponent("no-node-path", isDirectory: true)
        try fileManager.createDirectory(at: isolatedPath, withIntermediateDirectories: true)

        let originalPath = ProcessInfo.processInfo.environment["PATH"]
        setenv("PATH", isolatedPath.path, 1)
        defer {
            if let originalPath {
                setenv("PATH", originalPath, 1)
            } else {
                unsetenv("PATH")
            }
        }

        try writeExecutable(named: "yt-dlp", in: context.bundleBin, body: "#!/bin/sh\nif [ \"$1\" = \"--version\" ]; then echo 2026.01.01; fi\nexit 0\n")
        try writeExecutable(named: "ffmpeg", in: context.bundleBin)
        try writeExecutable(named: "ffprobe", in: context.bundleBin)
        try writeExecutable(named: "deno", in: context.bundleBin)
        try writeExecutable(named: "node", in: context.bundleBin)
        try writeExecutable(named: "aria2c", in: context.bundleBin)
        try writeExecutable(named: "AtomicParsley", in: context.bundleBin)
        try writeExecutable(
            named: "npm",
            in: context.bundleBin,
            body: "#!/usr/bin/env node\nprocess.exit(0)\n"
        )
        try writeExecutable(
            named: "npx",
            in: context.bundleBin,
            body: "#!/usr/bin/env node\nprocess.exit(0)\n"
        )
        try writeExecutable(
            named: "corepack",
            in: context.bundleBin,
            body: "#!/usr/bin/env node\nprocess.exit(0)\n"
        )

        let service = makeService(context: context)
        let report = service.installMissing(channel: .stable)

        XCTAssertTrue(report.failedDependencies.isEmpty)
        XCTAssertTrue(report.installedDependencies.contains(.node))
        let nodeDirectory = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/node/current", isDirectory: true)
        XCTAssertTrue(fileManager.isExecutableFile(atPath: nodeDirectory.appendingPathComponent("npm").path))
        XCTAssertTrue(fileManager.isExecutableFile(atPath: nodeDirectory.appendingPathComponent("npx").path))
        XCTAssertTrue(fileManager.isExecutableFile(atPath: nodeDirectory.appendingPathComponent("corepack").path))
    }

    private func makeService(context: (root: URL, appSupport: URL, bundleBin: URL)) -> ManagedDependencyService {
        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: context.appSupport,
            bundleBinURL: context.bundleBin
        )
        let engineCoordinator = EngineInstallCoordinator(
            fileManager: fileManager,
            appSupportURL: context.appSupport
        )
        return ManagedDependencyService(
            fileManager: fileManager,
            runtimeManager: runtimeManager,
            engineInstallCoordinator: engineCoordinator,
            bundleBinURL: context.bundleBin
        )
    }

    private func makeContext() throws -> (root: URL, appSupport: URL, bundleBin: URL) {
        let root = fileManager.temporaryDirectory
            .appendingPathComponent("managed-dependency-tests-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        try fileManager.createDirectory(at: appSupport, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: bundleBin, withIntermediateDirectories: true)
        return (root, appSupport, bundleBin)
    }

    private func writeExecutable(named name: String, in directory: URL, body: String = "#!/bin/sh\nexit 0\n") throws {
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try Data(body.utf8).write(to: url)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
}
