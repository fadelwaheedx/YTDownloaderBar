import Foundation

struct ToolPaths {
    let ytDlp: URL
    let ffmpeg: URL?
    let aria2c: URL?
}

final class ToolLocator {
    private let fileManager = FileManager.default
    private var isUITest: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest")
    }
    private var isUITestMissingTools: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitest-missing-tools")
    }

    func scan() -> (ytDlp: URL?, ffmpeg: URL?, aria2c: URL?) {
        if isUITestMissingTools {
            return (ytDlp: nil, ffmpeg: nil, aria2c: nil)
        }
        let ytDlp = locateToolIfExists(named: "yt-dlp", preferred: ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"])
        let ffmpeg = locateToolIfExists(named: "ffmpeg", preferred: ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"])
        let aria2c = locateToolIfExists(named: "aria2c", preferred: ["/opt/homebrew/bin/aria2c", "/usr/local/bin/aria2c"])
        return (ytDlp: ytDlp, ffmpeg: ffmpeg, aria2c: aria2c)
    }

    func locateBrew() -> URL? {
        locateToolIfExists(named: "brew", preferred: ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"])
    }

    func locate() throws -> ToolPaths {
        if isUITest {
            return ToolPaths(ytDlp: URL(fileURLWithPath: "/usr/bin/true"), ffmpeg: nil, aria2c: nil)
        }
        let ytDlp = try locateTool(named: "yt-dlp", preferred: ["/opt/homebrew/bin/yt-dlp", "/usr/local/bin/yt-dlp"])
        let ffmpeg = locateToolIfExists(named: "ffmpeg", preferred: ["/opt/homebrew/bin/ffmpeg", "/usr/local/bin/ffmpeg"])
        let aria2c = locateToolIfExists(named: "aria2c", preferred: ["/opt/homebrew/bin/aria2c", "/usr/local/bin/aria2c"])
        return ToolPaths(ytDlp: ytDlp, ffmpeg: ffmpeg, aria2c: aria2c)
    }

    private func locateTool(named name: String, preferred: [String]) throws -> URL {
        for path in preferred {
            if fileManager.isExecutableFile(atPath: path) {
                return URL(fileURLWithPath: path)
            }
        }
        if let fromPath = which(name: name) {
            return fromPath
        }
        throw NSError(domain: "ToolLocator", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing tool: \(name)"])
    }

    private func locateToolIfExists(named name: String, preferred: [String]) -> URL? {
        for path in preferred where fileManager.isExecutableFile(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        return which(name: name)
    }

    private func which(name: String) -> URL? {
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
