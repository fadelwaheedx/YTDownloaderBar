import Foundation

struct CommandPlan {
    var args: [String]
    var noPlaylistArgs: [String]
    var useConcurrentDownloads: Bool
    var useMultiProcess: Bool
    var flatPlaylistArgs: [String]
}

final class CommandBuilder {
    func supportsConcurrentDownloads(ytDlp: URL) -> Bool {
        let process = Process()
        process.executableURL = ytDlp
        process.arguments = ["--help"]
        let out = Pipe()
        process.standardOutput = out
        process.standardError = out
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return false }
        return text.contains("concurrent-downloads")
    }

    func build(job: DownloadJob, tools: ToolPaths) -> CommandPlan {
        var base = [String]()
        base.append(contentsOf: ["--add-metadata", "--no-overwrites", "--continue", "--concurrent-fragments", String(job.fragments)])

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

        if let ytArgs = youtubeExtractorArgs(job: job) {
            base.append(contentsOf: ["--extractor-args", ytArgs])
        }

        let output = job.outputFolder + "/" + job.outputTemplate
        base.append(contentsOf: ["-o", output])

        var formatArgs = [String]()
        if job.mediaType == .audioOnly {
            formatArgs.append(contentsOf: ["-f", "ba[ext=m4a]/ba", "-x", "--audio-format", job.audioFormat.rawValue, "--embed-thumbnail"])
        } else {
            let qualityFilter = qualityFlag(job.videoQuality)
            let vCodecPref = (job.compatibility == .appleCompatible) ? "[vcodec^=avc1]" : ""
            let formatStr = "bv*\(vCodecPref)[ext=mp4]\(qualityFilter)+ba[ext=m4a]/b[ext=mp4]\(qualityFilter)/b"
            formatArgs.append(contentsOf: ["-f", formatStr, "--embed-thumbnail", "--merge-output-format", "mp4"])
            if job.compatibility == .forceH264Recode {
                formatArgs.append(contentsOf: ["--recode-video", "mp4"])
            }
        }

        var playlistArgs = [String]()
        switch job.playlistMode {
        case .single:
            playlistArgs.append("--no-playlist")
        case .full:
            playlistArgs.append("--yes-playlist")
        case .range:
            playlistArgs.append(contentsOf: ["--yes-playlist", "--playlist-start", String(job.playlistStart ?? 1)])
            if let end = job.playlistEnd { playlistArgs.append(contentsOf: ["--playlist-end", String(end)]) }
        }

        var args = base + playlistArgs + formatArgs
        let noPlaylistArgs = base + ["--no-playlist"] + formatArgs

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

        var flatArgs = base + playlistArgs + ["--flat-playlist", "--print", "url"]

        return CommandPlan(
            args: args,
            noPlaylistArgs: noPlaylistArgs,
            useConcurrentDownloads: useConcurrent,
            useMultiProcess: useMultiProcess,
            flatPlaylistArgs: flatArgs
        )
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
}
