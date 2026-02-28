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
    private let ejsPolicyValidator: EJSTrustPolicyValidating
    private enum Aria2TuningProfile {
        case fastLAN
        case normal
        case unstable
    }

    init(ejsPolicyValidator: EJSTrustPolicyValidating = EJSComponentPolicy()) {
        self.ejsPolicyValidator = ejsPolicyValidator
    }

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
            "--js-runtimes", "node,deno",
            "--newline",
            "--progress",
            "--no-color",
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
        if case .success = ejsPolicyValidator.validate(remoteComponent: "ejs:github", sourceHost: "github.com") {
            base.append(contentsOf: ["--remote-components", "ejs:github"])
        }
        if let ffmpegLocation = ffmpegLocation(for: tools) {
            base.append(contentsOf: ["--ffmpeg-location", ffmpegLocation])
        }
        applyOutputConflictPolicy(job: job, base: &base)

        if let rate = job.rateLimit, !rate.isEmpty {
            base.append(contentsOf: ["--limit-rate", rate])
        }

        if job.liveFromStart {
            base.append("--live-from-start")
        }
        if let waitSeconds = job.waitForVideoSeconds, waitSeconds > 0 {
            base.append(contentsOf: ["--wait-for-video", String(waitSeconds)])
        }

        if let aria2c = tools.aria2c {
            base.append(contentsOf: ["--external-downloader", aria2c.path, "--external-downloader-args", aria2Arguments(for: job)])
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
        if job.subtitleMode != .none && job.embedSubtitles {
            base.append("--embed-subs")
        }

        if job.authMode == .cookiesFromBrowser, let browser = job.browserName {
            base.append(contentsOf: ["--cookies-from-browser", browser])
        } else if job.authMode == .cookiesFile, let path = job.cookiesFilePath {
            base.append(contentsOf: ["--cookies", path])
        }

        if let proxyArg = proxyArgument(job: job) {
            base.append(contentsOf: ["--proxy", proxyArg])
        }
        for (name, value) in filteredCustomHeaders(for: job) {
            base.append(contentsOf: ["--add-header", "\(name): \(value)"])
        }

        if let ytArgs = youtubeExtractorArgs(job: job) {
            base.append(contentsOf: ["--extractor-args", ytArgs])
        }

        let outputTemplate = resolvedOutputTemplate(job: job)
        let output = job.outputFolder + "/" + outputTemplate
        base.append(contentsOf: ["-o", output])

        var formatArgs = [String]()
        let customFormatSelector = normalizedOptionalValue(job.customFormatSelector)
        if job.mediaType == .audioOnly {
            let audioFormat = job.outputRecipe.extractAudio
                ? job.outputRecipe.extractedAudioFormat.rawValue
                : job.audioFormat.rawValue
            if let customFormatSelector {
                formatArgs.append(contentsOf: ["-f", customFormatSelector])
            } else {
                formatArgs.append(contentsOf: ["-f", "ba[ext=m4a]/ba"])
            }
            formatArgs.append(contentsOf: ["-x", "--audio-format", audioFormat])
            if job.embedThumbnail {
                formatArgs.append("--embed-thumbnail")
            }
        } else {
            let formatStr: String
            if let customFormatSelector {
                formatStr = customFormatSelector
            } else {
                let qualityFilter = qualityFlag(job.videoQuality)
                let vCodecPref = (job.compatibility == .appleCompatible) ? "[vcodec^=avc1]" : ""
                formatStr = "bv*\(vCodecPref)[ext=mp4]\(qualityFilter)+ba[ext=m4a]/b[ext=mp4]\(qualityFilter)/b"
            }
            let container = job.outputRecipe.container.rawValue
            formatArgs.append(contentsOf: ["-f", formatStr, "--merge-output-format", container])
            if job.embedThumbnail {
                formatArgs.append("--embed-thumbnail")
            }
            if job.compatibility == .forceH264Recode || job.outputRecipe.transcodeMode == .recode {
                formatArgs.append(contentsOf: ["--recode-video", container])
            }
        }
        if job.embedMetadata {
            formatArgs.append("--embed-metadata")
        }
        if let customFormatSort = normalizedOptionalValue(job.customFormatSort) {
            formatArgs.append(contentsOf: ["-S", customFormatSort])
        }
        switch job.chaptersMode {
        case .none:
            break
        case .embed:
            formatArgs.append("--embed-chapters")
        case .split:
            formatArgs.append("--split-chapters")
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

    private func filteredCustomHeaders(for job: DownloadJob) -> [(String, String)] {
        guard let rawHeaders = normalizedOptionalValue(job.customHTTPHeaders) else { return [] }
        let parsed = parseHeaders(rawHeaders)
        guard !parsed.isEmpty else { return [] }
        return parsed.filter { header in
            policyAllowsHeader(name: header.0, policy: job.networkHeaderPolicy)
        }
    }

    private func parseHeaders(_ rawHeaders: String) -> [(String, String)] {
        var entries: [(String, String)] = []
        let normalizedHeaders = rawHeaders
            .replacingOccurrences(of: "\\r\\n", with: "\n")
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalizedHeaders
            .split(whereSeparator: \.isNewline)
            .map { String($0) }
            .flatMap { line -> [String] in
                if line.contains(",") {
                    return line.split(separator: ",").map(String.init)
                }
                return [line]
            }

        for raw in lines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let separator = trimmed.firstIndex(of: ":") else { continue }
            let name = String(trimmed[..<separator]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(trimmed[trimmed.index(after: separator)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !value.isEmpty else { continue }
            entries.append((name, value))
        }
        return entries
    }

    private func policyAllowsHeader(name: String, policy: NetworkHeaderPolicy) -> Bool {
        let lowered = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch policy {
        case .safeDefault:
            return lowered != "authorization" && lowered != "cookie" && lowered != "x-forwarded-for"
        case .allowAuthorization:
            return lowered != "cookie" && lowered != "x-forwarded-for"
        case .unrestricted:
            return true
        }
    }

    private func normalizedOptionalValue(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func aria2Arguments(for job: DownloadJob) -> String {
        let conn = max(1, min(job.aria2cConnections, 16))
        let profile = aria2Profile(connectionCount: conn)

        let segmentSize: String
        let minSplitSize: String
        let retryWait: Int
        let maxTries: Int
        let timeout: Int

        switch profile {
        case .fastLAN:
            segmentSize = "1M"
            minSplitSize = "1M"
            retryWait = 2
            maxTries = 8
            timeout = 20
        case .normal:
            segmentSize = "1M"
            minSplitSize = "2M"
            retryWait = 3
            maxTries = 10
            timeout = 25
        case .unstable:
            segmentSize = "4M"
            minSplitSize = "8M"
            retryWait = 5
            maxTries = 15
            timeout = 35
        }

        return "aria2c:-x \(conn) -s \(conn) -k \(segmentSize) --file-allocation=none --max-connection-per-server=\(conn) --min-split-size=\(minSplitSize) --retry-wait=\(retryWait) --max-tries=\(maxTries) --timeout=\(timeout)"
    }

    private func aria2Profile(connectionCount: Int) -> Aria2TuningProfile {
        if connectionCount >= 12 {
            return .fastLAN
        }
        if connectionCount <= 4 {
            return .unstable
        }
        return .normal
    }
}
