import XCTest
@testable import YT_Downloader

final class ToolLocatorTests: XCTestCase {
    private let noPreferredPaths: (String, [String]) -> [String] = { _, _ in [] }
    private let fileManager = FileManager.default

    func testLocateThrowsWhenYTDlpMissing() {
        let locator = ToolLocator(scanOverride: {
            (ytDlp: nil, ffmpeg: URL(fileURLWithPath: "/usr/bin/true"), aria2c: nil)
        })

        XCTAssertThrowsError(try locator.locate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("yt-dlp"))
        }
    }

    func testLocateThrowsWhenFFmpegMissing() {
        let locator = ToolLocator(scanOverride: {
            (ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        })

        XCTAssertThrowsError(try locator.locate()) { error in
            XCTAssertTrue(error.localizedDescription.contains("ffmpeg"))
        }
    }

    func testLocateReturnsRequiredAndOptionalToolsWhenPresent() throws {
        let yt = URL(fileURLWithPath: "/usr/bin/true")
        let ff = URL(fileURLWithPath: "/usr/bin/true")
        let aria = URL(fileURLWithPath: "/usr/bin/true")
        let locator = ToolLocator(scanOverride: {
            (ytDlp: yt, ffmpeg: ff, aria2c: aria)
        })

        let tools = try locator.locate()
        XCTAssertEqual(tools.ytDlp.path, yt.path)
        XCTAssertEqual(tools.ffmpeg?.path, ff.path)
        XCTAssertEqual(tools.aria2c?.path, aria.path)
    }

    func testLocateBrewUsesInjectedOverride() {
        let expected = URL(fileURLWithPath: "/opt/homebrew/bin/brew")
        let locator = ToolLocator(brewOverride: { expected })
        XCTAssertEqual(locator.locateBrew(), expected)
    }

    func testLocateBrewFallsBackToWhichOverride() {
        let expected = URL(fileURLWithPath: "/tmp/fake/brew")
        let locator = ToolLocator(
            whichOverride: { name in
                name == "brew" ? expected : nil
            },
            preferredPathsOverride: noPreferredPaths
        )
        XCTAssertEqual(locator.locateBrew(), expected)
    }

    func testLocateBrewReturnsNilWhenOverrideReportsMissing() {
        let locator = ToolLocator(
            whichOverride: { _ in nil },
            preferredPathsOverride: noPreferredPaths
        )
        XCTAssertNil(locator.locateBrew())
    }

    func testLocateDenoFallsBackToWhichOverride() {
        let expected = URL(fileURLWithPath: "/tmp/fake/deno")
        let locator = ToolLocator(
            whichOverride: { name in
                name == "deno" ? expected : nil
            },
            preferredPathsOverride: noPreferredPaths
        )
        XCTAssertEqual(locator.locateDeno(), expected)
    }

    func testScanUsesUITestStubWhenUITestArgumentPresent() {
        let locator = ToolLocator(argumentsProvider: { ["--uitest"] })
        let scan = locator.scan()

        XCTAssertEqual(scan.ytDlp?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ffmpeg?.path, "/usr/bin/true")
        XCTAssertEqual(scan.aria2c?.path, "/usr/bin/true")
    }

    func testScanUsesRealDiscoveryWhenUITestRealRunArgumentPresent() {
        let expected: [String: URL] = [
            "yt-dlp": URL(fileURLWithPath: "/tmp/fake/yt-dlp"),
            "ffmpeg": URL(fileURLWithPath: "/tmp/fake/ffmpeg"),
            "aria2c": URL(fileURLWithPath: "/tmp/fake/aria2c"),
        ]
        let locator = ToolLocator(
            whichOverride: { name in expected[name] },
            preferredPathsOverride: noPreferredPaths,
            argumentsProvider: { ["--uitest", "--uitest-real-run"] }
        )
        let scan = locator.scan()

        XCTAssertEqual(scan.ytDlp, expected["yt-dlp"])
        XCTAssertEqual(scan.ffmpeg, expected["ffmpeg"])
        XCTAssertEqual(scan.aria2c, expected["aria2c"])
    }

    func testScanReturnsNoToolsWhenUITestMissingToolsArgumentPresent() {
        let locator = ToolLocator(argumentsProvider: { ["--uitest-missing-tools"] })
        let scan = locator.scan()

        XCTAssertNil(scan.ytDlp)
        XCTAssertNil(scan.ffmpeg)
        XCTAssertNil(scan.aria2c)
    }

    func testScanReturnsAria2MissingWhenOptionalToolsArgumentPresent() {
        let locator = ToolLocator(argumentsProvider: { ["--uitest-optional-tools-missing"] })
        let scan = locator.scan()

        XCTAssertEqual(scan.ytDlp?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ffmpeg?.path, "/usr/bin/true")
        XCTAssertNil(scan.aria2c)
    }

    func testScanUsesWhichOverrideForStandardToolDiscovery() {
        let expected: [String: URL] = [
            "yt-dlp": URL(fileURLWithPath: "/tmp/fake/yt-dlp"),
            "ffmpeg": URL(fileURLWithPath: "/tmp/fake/ffmpeg"),
            "aria2c": URL(fileURLWithPath: "/tmp/fake/aria2c"),
        ]
        let locator = ToolLocator(
            whichOverride: { name in expected[name] },
            preferredPathsOverride: noPreferredPaths,
            argumentsProvider: { [] }
        )
        let scan = locator.scan()

        XCTAssertEqual(scan.ytDlp, expected["yt-dlp"])
        XCTAssertEqual(scan.ffmpeg, expected["ffmpeg"])
        XCTAssertEqual(scan.aria2c, expected["aria2c"])
    }

    func testScanRecommendedDependenciesUsesUITestMissingAriaMode() {
        let locator = ToolLocator(argumentsProvider: { ["--uitest-missing-aria2c"] })
        let scan = locator.scanYtDlpRecommendedDependencies()

        XCTAssertEqual(scan.ffmpeg?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ffprobe?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ytDlpEjs?.path, "/usr/bin/true")
        XCTAssertEqual(scan.node?.path, "/usr/bin/true")
        XCTAssertNil(scan.aria2c)
    }

    func testScanRecommendedDependenciesUsesUITestStubWhenUITestArgumentPresent() {
        let locator = ToolLocator(argumentsProvider: { ["--uitest"] })
        let scan = locator.scanYtDlpRecommendedDependencies()

        XCTAssertEqual(scan.ffmpeg?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ffprobe?.path, "/usr/bin/true")
        XCTAssertEqual(scan.ytDlpEjs?.path, "/usr/bin/true")
        XCTAssertEqual(scan.deno?.path, "/usr/bin/true")
        XCTAssertEqual(scan.node?.path, "/usr/bin/true")
        XCTAssertEqual(scan.bun?.path, "/usr/bin/true")
        XCTAssertEqual(scan.quickJS?.path, "/usr/bin/true")
        XCTAssertEqual(scan.aria2c?.path, "/usr/bin/true")
    }

    func testScanRecommendedDependenciesUsesRealDiscoveryWhenUITestRealRunArgumentPresent() {
        let expected: [String: URL] = [
            "yt-dlp": URL(fileURLWithPath: "/tmp/fake/yt-dlp"),
            "ffmpeg": URL(fileURLWithPath: "/tmp/fake/ffmpeg"),
            "aria2c": URL(fileURLWithPath: "/tmp/fake/aria2c"),
            "ffprobe": URL(fileURLWithPath: "/tmp/fake/ffprobe"),
            "yt-dlp-ejs": URL(fileURLWithPath: "/tmp/fake/yt-dlp-ejs"),
            "deno": URL(fileURLWithPath: "/tmp/fake/deno"),
            "node": URL(fileURLWithPath: "/tmp/fake/node"),
            "bun": URL(fileURLWithPath: "/tmp/fake/bun"),
            "qjs": URL(fileURLWithPath: "/tmp/fake/qjs"),
        ]
        let locator = ToolLocator(
            whichOverride: { name in expected[name] },
            preferredPathsOverride: noPreferredPaths,
            argumentsProvider: { ["--uitest", "--uitest-real-run"] }
        )
        let scan = locator.scanYtDlpRecommendedDependencies()

        XCTAssertEqual(scan.ffmpeg, expected["ffmpeg"])
        XCTAssertEqual(scan.ffprobe, expected["ffprobe"])
        XCTAssertEqual(scan.ytDlpEjs, expected["yt-dlp-ejs"])
        XCTAssertEqual(scan.deno, expected["deno"])
        XCTAssertEqual(scan.node, expected["node"])
        XCTAssertEqual(scan.bun, expected["bun"])
        XCTAssertEqual(scan.quickJS, expected["qjs"])
        XCTAssertEqual(scan.aria2c, expected["aria2c"])
    }

    func testScanRecommendedDependenciesUsesNormalDiscoveryBranch() {
        let expected: [String: URL] = [
            "yt-dlp": URL(fileURLWithPath: "/tmp/fake/yt-dlp"),
            "ffmpeg": URL(fileURLWithPath: "/tmp/fake/ffmpeg"),
            "aria2c": URL(fileURLWithPath: "/tmp/fake/aria2c"),
            "ffprobe": URL(fileURLWithPath: "/tmp/fake/ffprobe"),
            "yt-dlp-ejs": URL(fileURLWithPath: "/tmp/fake/yt-dlp-ejs"),
            "deno": URL(fileURLWithPath: "/tmp/fake/deno"),
            "node": URL(fileURLWithPath: "/tmp/fake/node"),
            "bun": URL(fileURLWithPath: "/tmp/fake/bun"),
            "qjs": URL(fileURLWithPath: "/tmp/fake/qjs"),
        ]
        let locator = ToolLocator(
            whichOverride: { name in expected[name] },
            preferredPathsOverride: noPreferredPaths,
            argumentsProvider: { [] }
        )
        let scan = locator.scanYtDlpRecommendedDependencies()

        XCTAssertEqual(scan.ffmpeg, expected["ffmpeg"])
        XCTAssertEqual(scan.ffprobe, expected["ffprobe"])
        XCTAssertEqual(scan.ytDlpEjs, expected["yt-dlp-ejs"])
        XCTAssertEqual(scan.deno, expected["deno"])
        XCTAssertEqual(scan.node, expected["node"])
        XCTAssertEqual(scan.bun, expected["bun"])
        XCTAssertEqual(scan.quickJS, expected["qjs"])
        XCTAssertEqual(scan.aria2c, expected["aria2c"])
    }

    func testJavaScriptRuntimePreferenceOrder() {
        let denoURL = URL(fileURLWithPath: "/usr/bin/deno")
        let nodeURL = URL(fileURLWithPath: "/usr/bin/node")
        let bunURL = URL(fileURLWithPath: "/usr/bin/bun")
        let quickJSURL = URL(fileURLWithPath: "/usr/bin/qjs")
        let scan = YtDlpDependencyScan(
            ffmpeg: nil,
            ffprobe: nil,
            ytDlpEjs: nil,
            deno: denoURL,
            node: nodeURL,
            bun: bunURL,
            quickJS: quickJSURL,
            aria2c: nil
        )

        XCTAssertEqual(scan.javaScriptRuntime?.name, "deno")
        XCTAssertEqual(scan.javaScriptRuntime?.url, denoURL)
    }

    func testJavaScriptRuntimeFallsBackToNilWhenUnavailable() {
        XCTAssertNil(YtDlpDependencyScan.empty.javaScriptRuntime)
    }

    func testScanPrefersManagedRuntimeDependenciesWhenAvailable() throws {
        let root = fileManager.temporaryDirectory.appendingPathComponent("tool-locator-runtime-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        let managedFFmpeg = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/ffmpeg/current/ffmpeg")
        let managedAria = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/aria2c/current/aria2c")
        let systemFFmpeg = root.appendingPathComponent("system/ffmpeg")
        let systemAria = root.appendingPathComponent("system/aria2c")
        let systemYtDlp = root.appendingPathComponent("system/yt-dlp")
        try makeExecutable(at: managedFFmpeg)
        try makeExecutable(at: managedAria)
        try makeExecutable(at: systemFFmpeg)
        try makeExecutable(at: systemAria)
        try makeExecutable(at: systemYtDlp)

        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: appSupport,
            bundleBinURL: bundleBin
        )
        let systemMap: [String: URL] = [
            "yt-dlp": systemYtDlp,
            "ffmpeg": systemFFmpeg,
            "aria2c": systemAria,
        ]
        let locator = ToolLocator(
            whichOverride: { name in systemMap[name] },
            preferredPathsOverride: noPreferredPaths,
            runtimeManager: runtimeManager,
            argumentsProvider: { [] }
        )

        let scan = locator.scan()
        XCTAssertEqual(scan.ytDlp, systemYtDlp)
        XCTAssertEqual(scan.ffmpeg, managedFFmpeg)
        XCTAssertEqual(scan.aria2c, managedAria)
    }

    func testRecommendedDependencyScanPrefersManagedDenoWhenAvailable() throws {
        let root = fileManager.temporaryDirectory.appendingPathComponent("tool-locator-recommended-runtime-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        let managedDeno = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/deno/current/deno")
        let systemDeno = root.appendingPathComponent("system/deno")
        try makeExecutable(at: managedDeno)
        try makeExecutable(at: systemDeno)

        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: appSupport,
            bundleBinURL: bundleBin
        )
        let systemMap: [String: URL] = [
            "deno": systemDeno,
        ]
        let locator = ToolLocator(
            whichOverride: { name in systemMap[name] },
            preferredPathsOverride: noPreferredPaths,
            runtimeManager: runtimeManager,
            argumentsProvider: { [] }
        )

        let scan = locator.scanYtDlpRecommendedDependencies()
        XCTAssertEqual(scan.deno, managedDeno)
    }

    func testLocateDenoUsesManagedRuntimeWhenAvailable() throws {
        let root = fileManager.temporaryDirectory.appendingPathComponent("tool-locator-deno-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        let managedDeno = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/deno/current/deno")
        try makeExecutable(at: managedDeno)

        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: appSupport,
            bundleBinURL: bundleBin
        )
        let locator = ToolLocator(
            preferredPathsOverride: noPreferredPaths,
            runtimeManager: runtimeManager,
            argumentsProvider: { [] }
        )

        XCTAssertEqual(locator.locateDeno(), managedDeno)
    }

    func testLocateNpmPrefersManagedNpmSiblingWhenManagedNodeExists() throws {
        let root = fileManager.temporaryDirectory.appendingPathComponent("tool-locator-managed-npm-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        let managedNode = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/node/current/node")
        let managedNpm = managedNode.deletingLastPathComponent().appendingPathComponent("npm")
        let systemNode = root.appendingPathComponent("system/node")
        let systemNpm = root.appendingPathComponent("system/npm")
        try makeExecutable(at: managedNode)
        try makeExecutable(at: managedNpm)
        try makeExecutable(at: systemNode)
        try makeExecutable(at: systemNpm)

        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: appSupport,
            bundleBinURL: bundleBin
        )
        let locator = ToolLocator(
            whichOverride: { name in
                switch name {
                case "node":
                    return systemNode
                case "npm":
                    return systemNpm
                default:
                    return nil
                }
            },
            preferredPathsOverride: noPreferredPaths,
            runtimeManager: runtimeManager,
            argumentsProvider: { [] }
        )

        XCTAssertEqual(locator.locateNpm(), managedNpm)
    }

    func testLocateNpmFallsBackToSystemWhenManagedNpmMissing() throws {
        let root = fileManager.temporaryDirectory.appendingPathComponent("tool-locator-system-npm-\(UUID().uuidString)", isDirectory: true)
        let appSupport = root.appendingPathComponent("AppSupport", isDirectory: true)
        let bundleBin = root.appendingPathComponent("Bundle/bin", isDirectory: true)
        let managedNode = appSupport.appendingPathComponent("YTDownloaderBar/dependencies/node/current/node")
        let systemNode = root.appendingPathComponent("system/node")
        let systemNpm = root.appendingPathComponent("system/npm")
        try makeExecutable(at: managedNode)
        try makeExecutable(at: systemNode)
        try makeExecutable(at: systemNpm)

        let runtimeManager = DependencyRuntimeManager(
            fileManager: fileManager,
            appName: "YTDownloaderBar",
            applicationSupportURL: appSupport,
            bundleBinURL: bundleBin
        )
        let locator = ToolLocator(
            whichOverride: { name in
                switch name {
                case "node":
                    return systemNode
                case "npm":
                    return systemNpm
                default:
                    return nil
                }
            },
            preferredPathsOverride: noPreferredPaths,
            runtimeManager: runtimeManager,
            argumentsProvider: { [] }
        )

        XCTAssertEqual(locator.locateNpm(), systemNpm)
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
