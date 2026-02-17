import XCTest
@testable import YT_Downloader

final class DependencyRuntimeManagerTests: XCTestCase {
    private let fileManager = FileManager.default

    func testResolvePrefersManagedOverBundledAndSystem() throws {
        let context = try makeRuntimeContext()
        let managed = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/ffmpeg/current/ffmpeg")
        let bundled = context.bundleBin.appendingPathComponent("ffmpeg")
        let system = context.root.appendingPathComponent("system/ffmpeg")
        try makeExecutable(at: managed)
        try makeExecutable(at: bundled)
        try makeExecutable(at: system)

        let manager = makeManager(context: context)
        let resolved = manager.resolveBinary(for: .ffmpeg, systemFallback: system)

        XCTAssertEqual(resolved?.url, managed)
        XCTAssertEqual(resolved?.source, .managed)
    }

    func testResolveFallsBackToBundledWhenManagedMissing() throws {
        let context = try makeRuntimeContext()
        let bundled = context.bundleBin.appendingPathComponent("deno")
        let system = context.root.appendingPathComponent("system/deno")
        try makeExecutable(at: bundled)
        try makeExecutable(at: system)

        let manager = makeManager(context: context)
        let resolved = manager.resolveBinary(for: .deno, systemFallback: system)

        XCTAssertEqual(resolved?.url, bundled)
        XCTAssertEqual(resolved?.source, .bundled)
    }

    func testResolveFallsBackToSystemWhenManagedAndBundledMissing() throws {
        let context = try makeRuntimeContext()
        let system = context.root.appendingPathComponent("system/aria2c")
        try makeExecutable(at: system)

        let manager = makeManager(context: context)
        let resolved = manager.resolveBinary(for: .aria2c, systemFallback: system)

        XCTAssertEqual(resolved?.url, system)
        XCTAssertEqual(resolved?.source, .system)
    }

    func testManagedBinarySupportsLatestAndRootFallbackLocations() throws {
        let context = try makeRuntimeContext()
        let latest = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/ffprobe/latest/ffprobe")
        let root = context.appSupport
            .appendingPathComponent("YTDownloaderBar/dependencies/ffprobe/ffprobe")
        try makeExecutable(at: latest)
        try makeExecutable(at: root)

        let manager = makeManager(context: context)
        XCTAssertEqual(manager.managedBinaryURL(for: .ffprobe), latest)

        try fileManager.removeItem(at: latest)
        XCTAssertEqual(manager.managedBinaryURL(for: .ffprobe), root)
    }

    func testAtomicParsleyUsesExpectedManagedAndBundledName() throws {
        let context = try makeRuntimeContext()
        let bundled = context.bundleBin.appendingPathComponent("AtomicParsley")
        try makeExecutable(at: bundled)
        let manager = makeManager(context: context)

        XCTAssertEqual(manager.bundledBinaryURL(for: .atomicParsley), bundled)
    }

    private func makeManager(context: (root: URL, appSupport: URL, bundleBin: URL)) -> DependencyRuntimeManager {
        DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: context.appSupport,
            bundleBinURL: context.bundleBin
        )
    }

    private func makeRuntimeContext() throws -> (root: URL, appSupport: URL, bundleBin: URL) {
        let root = fileManager.temporaryDirectory.appendingPathComponent("runtime-manager-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        try fileManager.createDirectory(at: appSupport, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: bundleBin, withIntermediateDirectories: true)
        return (root, appSupport, bundleBin)
    }

    private func makeExecutable(at url: URL) throws {
        try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let contents = "#!/bin/sh\nexit 0\n"
        guard let data = contents.data(using: .utf8) else {
            XCTFail("Failed to encode fixture script")
            return
        }
        try data.write(to: url)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    }
}
