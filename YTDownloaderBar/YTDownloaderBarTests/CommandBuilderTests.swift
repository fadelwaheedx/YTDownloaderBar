import XCTest
@testable import YT_Downloader

final class CommandBuilderTests: XCTestCase {
    private func resourceURL(named: String) -> URL {
        let testFile = URL(fileURLWithPath: #file)
        return testFile.deletingLastPathComponent()
            .appendingPathComponent("Resources")
            .appendingPathComponent(named)
    }

    private func executableURL(named: String) -> URL {
        let url = resourceURL(named: named)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func testVideoArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com"])
        job.mediaType = .videoWithAudio
        job.videoQuality = .max720
        job.compatibility = .appleCompatible
        job.outputFolder = "/tmp"

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--merge-output-format"))
        XCTAssertTrue(plan.args.contains("mp4"))
        XCTAssertTrue(plan.args.contains("--extractor-args"))
        XCTAssertTrue(plan.args.contains("youtube:player_client=ios"))
    }

    func testAudioArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com"])
        job.mediaType = .audioOnly
        job.audioFormat = .mp3

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--audio-format"))
        XCTAssertTrue(plan.args.contains("mp3"))
        XCTAssertTrue(plan.args.contains("--embed-thumbnail"))
    }

    func testPlaylistRangeArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com/playlist"])
        job.playlistMode = .range
        job.playlistStart = 300
        job.playlistEnd = 350

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--yes-playlist"))
        XCTAssertTrue(plan.args.contains("--playlist-start"))
        XCTAssertTrue(plan.args.contains("300"))
        XCTAssertTrue(plan.args.contains("--playlist-end"))
        XCTAssertTrue(plan.args.contains("350"))
    }

    func testPlaylistRangeWithoutEndOmitsPlaylistEndArg() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com/playlist"])
        job.playlistMode = .range
        job.playlistStart = 1
        job.playlistEnd = nil

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--playlist-start"))
        XCTAssertFalse(plan.args.contains("--playlist-end"))
    }

    func testCookiesDisableYoutubeClientOverride() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://youtube.com/watch?v=abc"])
        job.compatibility = .androidWorkaround
        job.authMode = .cookiesFromBrowser
        job.browserName = "chrome"

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--cookies-from-browser"))
        XCTAssertFalse(plan.args.contains("--extractor-args"))
        XCTAssertFalse(plan.args.contains("youtube:player_client=android"))
    }

    func testSubtitleAndRateAndAria2Args() {
        let aria2URL = URL(fileURLWithPath: "/opt/homebrew/bin/aria2c")
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: aria2URL
        )
        var job = DownloadJob(urls: ["https://example.com"])
        job.subtitleMode = .auto
        job.subtitleLanguage = "fr"
        job.rateLimit = "1M"
        job.aria2cConnections = 6

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--write-auto-sub"))
        XCTAssertTrue(plan.args.contains("--sub-lang"))
        XCTAssertTrue(plan.args.contains("fr"))
        XCTAssertTrue(plan.args.contains("--limit-rate"))
        XCTAssertTrue(plan.args.contains("1M"))
        XCTAssertTrue(plan.args.contains("--external-downloader"))
        XCTAssertTrue(plan.args.contains(aria2URL.path))
    }

    func testVideo1080QualityAddsHeightConstraint() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com"])
        job.mediaType = .videoWithAudio
        job.videoQuality = .max1080

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let formatIndex = plan.args.firstIndex(of: "-f"), plan.args.indices.contains(formatIndex + 1) else {
            XCTFail("Missing -f format arg")
            return
        }
        let formatValue = plan.args[formatIndex + 1]
        XCTAssertTrue(formatValue.contains("height<=1080"))
    }

    func testForceH264AddsRecodeVideo() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com"])
        job.mediaType = .videoWithAudio
        job.compatibility = .forceH264Recode

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--recode-video"))
        XCTAssertTrue(plan.args.contains("mp4"))
    }

    func testMultiProcessFallbackWithoutConcurrentDownloads() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com/playlist"])
        job.playlistMode = .full
        job.concurrentDownloads = 4

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.useMultiProcess)
        XCTAssertFalse(plan.useConcurrentDownloads)
        XCTAssertFalse(plan.args.contains("--concurrent-downloads"))
    }
}
