import Foundation

enum RuntimeDependencySource: String, Equatable {
    case managed
    case bundled
    case system
}

enum RuntimeDependencyTool: String, CaseIterable {
    case ffmpeg
    case ffprobe
    case deno
    case node
    case aria2c
    case atomicParsley

    var directoryName: String {
        switch self {
        case .atomicParsley:
            return "AtomicParsley"
        default:
            return rawValue
        }
    }

    var executableNames: [String] {
        switch self {
        case .atomicParsley:
            return ["AtomicParsley"]
        default:
            return [rawValue]
        }
    }
}

struct RuntimeDependencyResolution: Equatable {
    let tool: RuntimeDependencyTool
    let url: URL
    let source: RuntimeDependencySource
}

final class DependencyRuntimeManager {
    private let fileManager: FileManager
    private let applicationSupportURL: URL
    private let bundleBinURL: URL?
    private let appName: String

    init(
        fileManager: FileManager = .default,
        appName: String = "YTDownloaderBar",
        applicationSupportURL: URL? = nil,
        bundleBinURL: URL? = Bundle.main.resourceURL?.appendingPathComponent("bin", isDirectory: true)
    ) {
        self.fileManager = fileManager
        self.appName = appName
        self.applicationSupportURL = applicationSupportURL
            ?? fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.bundleBinURL = bundleBinURL
    }

    func dependenciesRootURL() -> URL {
        applicationSupportURL
            .appendingPathComponent(appName, isDirectory: true)
            .appendingPathComponent("dependencies", isDirectory: true)
    }

    func managedToolDirectory(for tool: RuntimeDependencyTool) -> URL {
        dependenciesRootURL().appendingPathComponent(tool.directoryName, isDirectory: true)
    }

    func managedBinaryURL(for tool: RuntimeDependencyTool) -> URL? {
        let base = managedToolDirectory(for: tool)
        for name in tool.executableNames {
            let candidates = [
                base.appendingPathComponent("current", isDirectory: true).appendingPathComponent(name),
                base.appendingPathComponent("latest", isDirectory: true).appendingPathComponent(name),
                base.appendingPathComponent(name),
            ]
            if let match = firstExecutable(in: candidates) {
                return match
            }
        }
        return nil
    }

    func bundledBinaryURL(for tool: RuntimeDependencyTool) -> URL? {
        guard let bundleBinURL else { return nil }
        let candidates = tool.executableNames.map { bundleBinURL.appendingPathComponent($0) }
        return firstExecutable(in: candidates)
    }

    func resolveBinary(for tool: RuntimeDependencyTool, systemFallback: URL?) -> RuntimeDependencyResolution? {
        if let managed = managedBinaryURL(for: tool) {
            return RuntimeDependencyResolution(tool: tool, url: managed, source: .managed)
        }
        if let bundled = bundledBinaryURL(for: tool) {
            return RuntimeDependencyResolution(tool: tool, url: bundled, source: .bundled)
        }
        if let systemFallback {
            return RuntimeDependencyResolution(tool: tool, url: systemFallback, source: .system)
        }
        return nil
    }

    private func firstExecutable(in urls: [URL]) -> URL? {
        urls.first(where: { fileManager.isExecutableFile(atPath: $0.path) })
    }
}
