import Foundation
import Darwin

struct CommandPlan {
    var args: [String]
    var noPlaylistArgs: [String]
    var useConcurrentDownloads: Bool
    var useMultiProcess: Bool
    var flatPlaylistArgs: [String]
}

final class CommandBuilder {
    private let capabilityProbeTimeout: TimeInterval = 2.0

    func supportsConcurrentDownloads(ytDlp: URL) -> Bool {
        let process = Process()
        process.executableURL = ytDlp
        process.arguments = ["--help"]
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("yt-dlp-help-\(UUID().uuidString)")
            .appendingPathExtension("log")
        _ = FileManager.default.createFile(atPath: outputURL.path, contents: nil)
        guard let outputHandle = try? FileHandle(forWritingTo: outputURL) else { return false }
        defer {
            try? FileManager.default.removeItem(at: outputURL)
        }
        process.standardOutput = outputHandle
        process.standardError = outputHandle
        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            completion.signal()
        }
        do { try process.run() } catch { return false }
        let timedOut = completion.wait(timeout: .now() + capabilityProbeTimeout) == .timedOut
        if timedOut {
            process.terminate()
            let terminatedGracefully = completion.wait(timeout: .now() + 0.2) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            if process.isRunning {
                process.waitUntilExit()
            }
            try? outputHandle.close()
            process.terminationHandler = nil
            return false
        }
        process.terminationHandler = nil
        try? outputHandle.synchronize()
        try? outputHandle.close()
        let data = (try? Data(contentsOf: outputURL)) ?? Data()
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("concurrent-downloads")
    }

    func build(job: DownloadJob, tools: ToolPaths) -> CommandPlan {
        var base = [String]()
        let tempPath = temporaryPath(for: job)
        base.append(contentsOf: [
            "--js-runtimes", "node",
            "--remote-components", "ejs:github",
            "--newline",
            "--progress",
            "--no-color",
            "--add-metadata",
            "--continue",
            "--concurrent-fragments", String(job.fragments),
            "--progress-template", "download:dl=%(progress.downloaded_bytes)s:tot=%(progress.total_bytes)s:eta=%(progress.eta)s:spd=%(progress.speed)s:pc=%(progress._percent_str)s",
            "--progress-template", "postprocess:pp=%(progress.status)s:pc=%(progress._percent_str)s",
            "--progress-template", "retry:rt=%(progress.status)s",
            "--print", "before_dl:ID=%(id)s",
            "--print", "before_dl:TITLE=%(title)s",
            "--print", "after_move:FILE=%(filepath)s",
            "--print-json",
            "--postprocessor-args", "ffmpeg:-progress pipe:1 -nostats",
            "--retries", "10",
            "--fragment-retries", "10",
            "--retry-sleep", "1:5:2",
            "--socket-timeout", "20",
            "--windows-filenames",
            "--no-mtime",
            "-P", "temp:\(tempPath)"
        ])
        if let ffmpegLocation = ffmpegLocation(for: tools) {
            base.append(contentsOf: ["--ffmpeg-location", ffmpegLocation])
        }
        applyOutputConflictPolicy(job: job, base: &base)

        if let rate = job.rateLimit, !rate.isEmpty {
            base.append(contentsOf: ["--limit-rate", rate])
        }

        if let aria2c = tools.aria2c {
            let conn = max(1, job.aria2cConnections)
            base.append(contentsOf: ["--external-downloader", aria2c.path, "--external-downloader-args", "aria2c: -x \(conn) -s \(conn) -k 1M"])
        }

        switch job.subtitleMode {
        case .none:
            break
        case .auto:
            let lang = job.subtitleLanguage ?? "en"
            base.append(contentsOf: ["--write-auto-sub", "--sub-lang", lang])
        case .all:
            base.append(contentsOf: ["--write-subs", "--all-subs"])
        }

        if job.authMode == .cookiesFromBrowser, let browser = job.browserName {
            base.append(contentsOf: ["--cookies-from-browser", browser])
        } else if job.authMode == .cookiesFile, let path = job.cookiesFilePath {
            base.append(contentsOf: ["--cookies", path])
        }

        if let proxyArg = proxyArgument(job: job) {
            base.append(contentsOf: ["--proxy", proxyArg])
        }

        if let ytArgs = youtubeExtractorArgs(job: job) {
            base.append(contentsOf: ["--extractor-args", ytArgs])
        }

        let outputTemplate = resolvedOutputTemplate(job: job)
        let output = job.outputFolder + "/" + outputTemplate
        base.append(contentsOf: ["-o", output])

        var formatArgs = [String]()
        if job.mediaType == .audioOnly {
            let audioFormat = job.outputRecipe.extractAudio
                ? job.outputRecipe.extractedAudioFormat.rawValue
                : job.audioFormat.rawValue
            formatArgs.append(contentsOf: ["-f", "ba[ext=m4a]/ba", "-x", "--audio-format", audioFormat, "--embed-thumbnail"])
        } else {
            let qualityFilter = qualityFlag(job.videoQuality)
            let vCodecPref = (job.compatibility == .appleCompatible) ? "[vcodec^=avc1]" : ""
            let formatStr = "bv*\(vCodecPref)[ext=mp4]\(qualityFilter)+ba[ext=m4a]/b[ext=mp4]\(qualityFilter)/b"
            let container = job.outputRecipe.container.rawValue
            formatArgs.append(contentsOf: ["-f", formatStr, "--embed-thumbnail", "--merge-output-format", container])
            if job.compatibility == .forceH264Recode || job.outputRecipe.transcodeMode == .recode {
                formatArgs.append(contentsOf: ["--recode-video", container])
            }
        }

        var playlistArgs = [String]()
        switch job.playlistMode {
        case .single:
            playlistArgs.append("--no-playlist")
        case .full:
            playlistArgs.append("--yes-playlist")
        case .range:
            let start = max(1, job.playlistStart ?? 1)
            let end = max(start, job.playlistEnd ?? start)
            playlistArgs.append(contentsOf: ["--yes-playlist", "--playlist-items", "\(start)-\(end)"])
        }
        if job.playlistMode != .single {
            playlistArgs.append(contentsOf: ["--download-archive", downloadArchivePath()])
        }

        let customArgs = tokenizeArguments(job.extraYtDlpArguments)

        var args = base + playlistArgs + formatArgs
        var noPlaylistArgs = base + ["--no-playlist"] + formatArgs

        let supports = supportsConcurrentDownloads(ytDlp: tools.ytDlp)
        var useConcurrent = false
        var useMultiProcess = false
        if job.playlistMode != .single, job.concurrentDownloads > 1 {
            if supports {
                useConcurrent = true
                args.append(contentsOf: ["--concurrent-downloads", String(job.concurrentDownloads)])
            } else {
                useMultiProcess = true
            }
        }

        if !customArgs.isEmpty {
            args.append(contentsOf: customArgs)
            noPlaylistArgs.append(contentsOf: customArgs)
        }

        let flatArgs = base + playlistArgs + customArgs + ["--flat-playlist", "--print", "url"]

        return CommandPlan(
            args: args,
            noPlaylistArgs: noPlaylistArgs,
            useConcurrentDownloads: useConcurrent,
            useMultiProcess: useMultiProcess,
            flatPlaylistArgs: flatArgs
        )
    }

    private func applyOutputConflictPolicy(job: DownloadJob, base: inout [String]) {
        switch job.outputConflictPolicy {
        case .skip:
            base.append(contentsOf: ["--no-overwrites"])
        case .overwrite:
            base.append("--force-overwrites")
        case .autoRename:
            base.append(contentsOf: ["--no-overwrites"])
        }
    }

    private func resolvedOutputTemplate(job: DownloadJob) -> String {
        guard job.outputConflictPolicy == .autoRename else {
            return job.outputTemplate
        }
        let suffix = " [\(job.id.uuidString.prefix(8))]"
        if let dotExtRange = job.outputTemplate.range(of: ".%(ext)s", options: [.backwards]) {
            var templ = job.outputTemplate
            templ.insert(contentsOf: suffix, at: dotExtRange.lowerBound)
            return templ
        }
        return job.outputTemplate + suffix
    }

    private func qualityFlag(_ quality: VideoQuality) -> String {
        switch quality {
        case .best: return ""
        case .max1440: return "[height<=1440]"
        case .max1080: return "[height<=1080]"
        case .max720: return "[height<=720]"
        case .max480: return "[height<=480]"
        case .max360: return "[height<=360]"
        }
    }

    private func temporaryPath(for job: DownloadJob) -> String {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return NSTemporaryDirectory()
        }
        let tempDirectory = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("tmp", isDirectory: true)
            .appendingPathComponent(job.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
        return tempDirectory.path
    }

    private func downloadArchivePath() -> String {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("YTDownloaderBar-download-archive.txt").path
        }
        let archiveDirectory = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("archive", isDirectory: true)
        try? FileManager.default.createDirectory(at: archiveDirectory, withIntermediateDirectories: true)
        return archiveDirectory.appendingPathComponent("download-archive.txt").path
    }

    private func ffmpegLocation(for tools: ToolPaths) -> String? {
        guard let ffmpegURL = tools.ffmpeg else { return nil }
        return ffmpegURL.deletingLastPathComponent().path
    }

    private func youtubeExtractorArgs(job: DownloadJob) -> String? {
        let usesCookies = job.authMode != .none
        guard !usesCookies else { return nil }
        switch job.compatibility {
        case .appleCompatible:
            return "youtube:player_client=ios"
        case .androidWorkaround:
            return "youtube:player_client=android"
        default:
            return nil
        }
    }

    private func proxyArgument(job: DownloadJob) -> String? {
        guard let proxyType = job.proxyType, proxyType != .none else { return nil }
        let rawAddress = (job.proxyAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawAddress.isEmpty else { return nil }
        if rawAddress.contains("://") {
            return rawAddress
        }

        let scheme: String
        switch proxyType {
        case .http:
            scheme = "http"
        case .socks5:
            scheme = "socks5"
        case .socks4:
            scheme = "socks4"
        case .none:
            return nil
        }

        var proxy = "\(scheme)://"
        let user = (job.proxyUser ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let password = job.proxyPassword ?? ""
        if !user.isEmpty {
            let encodedUser = user.addingPercentEncoding(withAllowedCharacters: .urlUserAllowed) ?? user
            if password.isEmpty {
                proxy += "\(encodedUser)@"
            } else {
                let encodedPassword = password.addingPercentEncoding(withAllowedCharacters: .urlPasswordAllowed) ?? password
                proxy += "\(encodedUser):\(encodedPassword)@"
            }
        }

        proxy += rawAddress
        if let port = job.proxyPort, port > 0 {
            proxy += ":\(port)"
        }
        return proxy
    }

    private func tokenizeArguments(_ raw: String) -> [String] {
        var tokens = [String]()
        var current = ""
        var activeQuote: Character?
        var isEscaping = false

        for char in raw {
            if isEscaping {
                current.append(char)
                isEscaping = false
                continue
            }

            if char == "\\" {
                if activeQuote == "'" {
                    current.append(char)
                } else {
                    isEscaping = true
                }
                continue
            }

            if let quote = activeQuote {
                if char == quote {
                    activeQuote = nil
                } else {
                    current.append(char)
                }
                continue
            }

            if char == "\"" || char == "'" {
                activeQuote = char
                continue
            }

            if char.isWhitespace {
                if !current.isEmpty {
                    tokens.append(current)
                    current = ""
                }
                continue
            }

            current.append(char)
        }

        if isEscaping {
            current.append("\\")
        }

        if !current.isEmpty {
            tokens.append(current)
        }

        return tokens
    }
}
