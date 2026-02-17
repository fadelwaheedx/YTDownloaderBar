import Foundation

struct ToolPaths {
    let ytDlp: URL
    let ffmpeg: URL?
    let aria2c: URL?
}

struct YtDlpDependencyScan {
    let ffmpeg: URL?
    let ffprobe: URL?
    let ytDlpEjs: URL?
    let deno: URL?
    let node: URL?
    let bun: URL?
    let quickJS: URL?
    let aria2c: URL?

    static let empty = YtDlpDependencyScan(
        ffmpeg: nil,
        ffprobe: nil,
        ytDlpEjs: nil,
        deno: nil,
        node: nil,
        bun: nil,
        quickJS: nil,
        aria2c: nil
    )

    var javaScriptRuntime: (name: String, url: URL)? {
        if let node { return ("node", node) }
        if let deno { return ("deno", deno) }
        if let bun { return ("bun", bun) }
        if let quickJS { return ("quickjs", quickJS) }
        return nil
    }
}

final class ToolLocator {
    private let fileManager = FileManager.default
    private let scanOverride: (() -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?))?
    private let brewOverride: (() -> URL?)?
    private let whichOverride: ((String) -> URL?)?
    private let preferredPathsOverride: ((String, [String]) -> [String])?
    private let argumentsProvider: () -> [String]
    private let runtimeManager: DependencyRuntimeManager?
    private var isUITest: Bool {
        argumentsProvider().contains("--uitest")
    }
    private var isUITestMissingTools: Bool {
        argumentsProvider().contains("--uitest-missing-tools")
    }
    private var isUITestAria2Missing: Bool {
        let arguments = argumentsProvider()
        // Keep backward compatibility with older test launch arguments.
        return arguments.contains("--uitest-missing-aria2c") || arguments.contains("--uitest-optional-tools-missing")
    }

    init(
        scanOverride: (() -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?))? = nil,
        brewOverride: (() -> URL?)? = nil,
        whichOverride: ((String) -> URL?)? = nil,
        preferredPathsOverride: ((String, [String]) -> [String])? = nil,
        runtimeManager: DependencyRuntimeManager? = DependencyRuntimeManager(),
        argumentsProvider: @escaping () -> [String] = { ProcessInfo.processInfo.arguments }
    ) {
        self.scanOverride = scanOverride
        self.brewOverride = brewOverride
        self.whichOverride = whichOverride
        self.preferredPathsOverride = preferredPathsOverride
        self.runtimeManager = runtimeManager
        self.argumentsProvider = argumentsProvider
    }

    func scan() -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?) {
        if let scanOverride {
            return scanOverride()
        }
        if isUITestMissingTools {
            return (ytDlp: nil, ffmpeg: nil, aria2c: nil)
        }
        if isUITestAria2Missing {
            let stub = URL(fileURLWithPath: "/usr/bin/true")
            return (ytDlp: stub, ffmpeg: stub, aria2c: nil)
        }
        if isUITest {
            let stub = URL(fileURLWithPath: "/usr/bin/true")
            return (ytDlp: stub, ffmpeg: stub, aria2c: stub)
        }
        let ytDlp = locateToolIfExists(named: "yt-dlp", preferred: ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"])
        let ffmpegSystem = locateToolIfExists(named: "ffmpeg", preferred: ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"])
        let aria2cSystem = locateToolIfExists(named: "aria2c", preferred: ["/opt/homebrew/bin/aria2c", "/usr/local/bin/aria2c"])
        let ffmpeg = runtimeManager?.resolveBinary(for: .ffmpeg, systemFallback: ffmpegSystem)?.url ?? ffmpegSystem
        let aria2c = runtimeManager?.resolveBinary(for: .aria2c, systemFallback: aria2cSystem)?.url ?? aria2cSystem
        return (ytDlp: ytDlp, ffmpeg: ffmpeg, aria2c: aria2c)
    }

    func locateBrew() -> URL? {
        if let brewOverride {
            return brewOverride()
        }
        return locateToolIfExists(named: "brew", preferred: ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"])
    }

    func locateNpm() -> URL? {
        let systemNode = locateToolIfExists(named: "node", preferred: ["/opt/homebrew/bin/node", "/usr/local/bin/node"])
        if let resolvedNode = runtimeManager?.resolveBinary(for: .node, systemFallback: systemNode)?.url {
            let bundledNpm = resolvedNode.deletingLastPathComponent().appendingPathComponent("npm")
            if fileManager.isExecutableFile(atPath: bundledNpm.path) {
                return bundledNpm
            }
        }
        return locateToolIfExists(named: "npm", preferred: ["/opt/homebrew/bin/npm", "/usr/local/bin/npm"])
    }

    func locateDeno() -> URL? {
        let systemDeno = locateToolIfExists(named: "deno", preferred: ["/opt/homebrew/bin/deno", "/usr/local/bin/deno"])
        return runtimeManager?.resolveBinary(for: .deno, systemFallback: systemDeno)?.url ?? systemDeno
    }

    func locate() throws -> ToolPaths {
        let detected = scan()
        guard let ytDlp = detected.ytDlp else {
            throw missingToolError(name: "yt-dlp")
        }
        guard let ffmpeg = detected.ffmpeg else {
            throw missingToolError(name: "ffmpeg")
        }
        return ToolPaths(ytDlp: ytDlp, ffmpeg: ffmpeg, aria2c: detected.aria2c)
    }

    func scanYtDlpRecommendedDependencies() -> YtDlpDependencyScan {
        if isUITestMissingTools {
            return YtDlpDependencyScan(
                ffmpeg: nil,
                ffprobe: nil,
                ytDlpEjs: nil,
                deno: nil,
                node: nil,
                bun: nil,
                quickJS: nil,
                aria2c: nil
            )
        }
        if isUITestAria2Missing {
            let stub = URL(fileURLWithPath: "/usr/bin/true")
            return YtDlpDependencyScan(
                ffmpeg: stub,
                ffprobe: stub,
                ytDlpEjs: stub,
                deno: stub,
                node: stub,
                bun: stub,
                quickJS: stub,
                aria2c: nil
            )
        }
        if isUITest {
            let stub = URL(fileURLWithPath: "/usr/bin/true")
            return YtDlpDependencyScan(
                ffmpeg: stub,
                ffprobe: stub,
                ytDlpEjs: stub,
                deno: stub,
                node: stub,
                bun: stub,
                quickJS: stub,
                aria2c: stub
            )
        }

        let base = scan()
        let ffprobeSystem = locateToolIfExists(named: "ffprobe", preferred: ["/opt/homebrew/bin/ffprobe", "/usr/local/bin/ffprobe"])
        let ffprobe = runtimeManager?.resolveBinary(for: .ffprobe, systemFallback: ffprobeSystem)?.url ?? ffprobeSystem
        let ytDlpEjs = locateToolIfExists(named: "yt-dlp-ejs", preferred: ["/opt/homebrew/bin/yt-dlp-ejs", "/usr/local/bin/yt-dlp-ejs"])
        let denoSystem = locateToolIfExists(named: "deno", preferred: ["/opt/homebrew/bin/deno", "/usr/local/bin/deno"])
        let deno = runtimeManager?.resolveBinary(for: .deno, systemFallback: denoSystem)?.url ?? denoSystem
        let nodeSystem = locateToolIfExists(named: "node", preferred: ["/opt/homebrew/bin/node", "/usr/local/bin/node"])
        let node = runtimeManager?.resolveBinary(for: .node, systemFallback: nodeSystem)?.url ?? nodeSystem
        let bun = locateToolIfExists(named: "bun", preferred: ["/opt/homebrew/bin/bun", "/usr/local/bin/bun"])
        let quickJS = locateToolIfExists(named: "qjs", preferred: ["/opt/homebrew/bin/qjs", "/usr/local/bin/qjs"])

        return YtDlpDependencyScan(
            ffmpeg: base.ffmpeg,
            ffprobe: ffprobe,
            ytDlpEjs: ytDlpEjs,
            deno: deno,
            node: node,
            bun: bun,
            quickJS: quickJS,
            aria2c: base.aria2c
        )
    }

    private func missingToolError(name: String) -> NSError {
        NSError(
            domain: "ToolLocator",
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "Missing tool: \(name)"]
        )
    }

    private func locateToolIfExists(named name: String, preferred: [String]) -> URL? {
        let resolvedPreferred = preferredPathsOverride?(name, preferred) ?? preferred
        for path in resolvedPreferred where fileManager.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        if let fromPath = runWhich(name: name) {
            return fromPath
        }
        return nil
    }

    private func runWhich(name: String) -> URL? {
        if let whichOverride {
            return whichOverride(name)
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/which")
        process.arguments = [name]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let path = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines), !path.isEmpty else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }

}
