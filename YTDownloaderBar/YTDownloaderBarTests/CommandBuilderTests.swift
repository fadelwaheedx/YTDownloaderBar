import XCTest
@testable import YT_Downloader

final class CommandBuilderTests: XCTestCase {
    private struct StubEJSValidator: EJSTrustPolicyValidating {
        let result: Result<EJSTrustPolicy, EJSTrustValidationError>

        func validate(remoteComponent: String, sourceHost: String) -> Result<EJSTrustPolicy, EJSTrustValidationError> {
            result
        }
    }

    private func executableURL(named: String) -> URL {
        TestExecutableFixture.make(named: named)
    }

    func testVideoArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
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
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.mediaType = .audioOnly
        job.audioFormat = .mp3

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--audio-format"))
        XCTAssertTrue(plan.args.contains("mp3"))
        XCTAssertTrue(plan.args.contains("--embed-thumbnail"))
    }

    func testOutputConflictSkipAddsNoOverwriteFlags() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputConflictPolicy = .skip

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--no-overwrites"))
        XCTAssertTrue(plan.args.contains("--continue"))
    }

    func testOutputConflictOverwriteAddsForceOverwrite() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputConflictPolicy = .overwrite

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--force-overwrites"))
        XCTAssertFalse(plan.args.contains("--no-overwrites"))
    }

    func testOutputConflictAutoRenameAppendsUniqueTemplateSuffix() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputConflictPolicy = .autoRename
        job.outputTemplate = "%(title)s.%(ext)s"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let outputFlagIndex = plan.args.firstIndex(of: "-o"), plan.args.indices.contains(outputFlagIndex + 1) else {
            XCTFail("Missing output argument")
            return
        }
        let outputValue = plan.args[outputFlagIndex + 1]
        XCTAssertTrue(outputValue.contains("["))
        XCTAssertTrue(outputValue.contains("].%(ext)s"))
    }

    func testPlaylistRangeArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        job.playlistMode = .range
        job.playlistStart = 300
        job.playlistEnd = 350

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--yes-playlist"))
        XCTAssertTrue(plan.args.contains("--playlist-items"))
        XCTAssertTrue(plan.args.contains("300-350"))
    }

    func testPlaylistRangeWithoutEndFallsBackToSingleItemRange() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        job.playlistMode = .range
        job.playlistStart = 1
        job.playlistEnd = nil

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--playlist-items"))
        XCTAssertTrue(plan.args.contains("1-1"))
    }

    func testPlaylistSingleAndFullEmitExpectedFlags() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var singleJob = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        singleJob.playlistMode = .single
        let singlePlan = CommandBuilder().build(job: singleJob, tools: tools)
        XCTAssertTrue(singlePlan.args.contains("--no-playlist"))
        XCTAssertFalse(singlePlan.args.contains("--yes-playlist"))

        var fullJob = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        fullJob.playlistMode = .full
        let fullPlan = CommandBuilder().build(job: fullJob, tools: tools)
        XCTAssertTrue(fullPlan.args.contains("--yes-playlist"))
        XCTAssertFalse(fullPlan.args.contains("--no-playlist"))
    }

    func testCookiesDisableYoutubeClientOverride() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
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
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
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

        guard let argsIndex = plan.args.firstIndex(of: "--external-downloader-args"),
              plan.args.indices.contains(argsIndex + 1) else {
            XCTFail("Missing aria2 downloader args")
            return
        }
        let aria2Args = plan.args[argsIndex + 1]
        XCTAssertTrue(aria2Args.hasPrefix("aria2c:"))
        XCTAssertTrue(aria2Args.contains("-x 6 -s 6"))
        XCTAssertTrue(aria2Args.contains("--file-allocation=none"))
        XCTAssertTrue(aria2Args.contains("--min-split-size=2M"))
        XCTAssertTrue(aria2Args.contains("--retry-wait=3"))
    }

    func testUnstableAria2ProfileUsesLargerSegmentsAndHigherRetryBudget() {
        let aria2URL = URL(fileURLWithPath: "/opt/homebrew/bin/aria2c")
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: aria2URL
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.fragments = 4
        job.aria2cConnections = 4

        let plan = CommandBuilder().build(job: job, tools: tools)

        guard let argsIndex = plan.args.firstIndex(of: "--external-downloader-args"),
              plan.args.indices.contains(argsIndex + 1) else {
            XCTFail("Missing aria2 downloader args")
            return
        }
        let aria2Args = plan.args[argsIndex + 1]
        XCTAssertTrue(aria2Args.hasPrefix("aria2c:"))
        XCTAssertTrue(aria2Args.contains("-k 4M"))
        XCTAssertTrue(aria2Args.contains("--min-split-size=8M"))
        XCTAssertTrue(aria2Args.contains("--max-tries=15"))
        XCTAssertTrue(aria2Args.contains("--timeout=35"))
    }

    func testProxySettingsEmitProxyArgument() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.proxyType = .socks5
        job.proxyAddress = "127.0.0.1"
        job.proxyPort = 1080
        job.proxyUser = "alice"
        job.proxyPassword = "p@ss"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let proxyFlagIndex = plan.args.firstIndex(of: "--proxy"), plan.args.indices.contains(proxyFlagIndex + 1) else {
            XCTFail("Expected --proxy argument")
            return
        }
        XCTAssertEqual(plan.args[proxyFlagIndex + 1], "socks5://alice:p%40ss@127.0.0.1:1080")
    }

    func testProxyWithoutAddressIsIgnored() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.proxyType = .http
        job.proxyAddress = "  "
        job.proxyPort = 8080

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertFalse(plan.args.contains("--proxy"))
    }

    func testExtraYTDlpArgumentsAreTokenizedAndApplied() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.extraYtDlpArguments = "--geo-bypass --download-sections \"*00:10-00:30\" --postprocessor-args 'ffmpeg:-v quiet'"

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--geo-bypass"))
        XCTAssertTrue(plan.args.contains("--download-sections"))
        XCTAssertTrue(plan.args.contains("*00:10-00:30"))
        XCTAssertTrue(plan.args.contains("--postprocessor-args"))
        XCTAssertTrue(plan.args.contains("ffmpeg:-v quiet"))
    }

    func testVideo1080QualityAddsHeightConstraint() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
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
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.mediaType = .videoWithAudio
        job.compatibility = .forceH264Recode

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--recode-video"))
        XCTAssertTrue(plan.args.contains("mp4"))
    }

    func testPlanAddsProgressTemplateAsNDJSON() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        let job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        let plan = CommandBuilder().build(job: job, tools: tools)

        XCTAssertTrue(plan.args.contains("--progress-template"))
        XCTAssertTrue(plan.args.contains("download:dl=%(progress.downloaded_bytes)s:tot=%(progress.total_bytes)s:eta=%(progress.eta)s:spd=%(progress.speed)s:pc=%(progress._percent_str)s"))
    }

    func testPlanAddsNodeRuntimeAndRemoteEJSFlags() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        let job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        let validator = StubEJSValidator(result: .success(.strictDefault))
        let plan = CommandBuilder(ejsPolicyValidator: validator).build(job: job, tools: tools)

        XCTAssertTrue(plan.args.contains("--js-runtimes"))
        XCTAssertTrue(plan.args.contains("node"))
        XCTAssertTrue(plan.args.contains("--remote-components"))
        XCTAssertTrue(plan.args.contains("ejs:github"))
    }

    func testPolicyFailureRemovesRemoteComponentFlag() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        let job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        let validator = StubEJSValidator(result: .failure(.trustPolicyUnavailable))

        let plan = CommandBuilder(ejsPolicyValidator: validator).build(job: job, tools: tools)
        XCTAssertFalse(plan.args.contains("--remote-components"))
        XCTAssertFalse(plan.args.contains("ejs:github"))
    }

    func testPlaylistJobsIncludeDownloadArchive() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        job.playlistMode = .full

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--download-archive"))
    }

    func testPlanAddsFFmpegProgressArgs() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        let job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        let plan = CommandBuilder().build(job: job, tools: tools)

        XCTAssertTrue(plan.args.contains("--postprocessor-args"))
        XCTAssertTrue(plan.args.contains("ffmpeg:-progress pipe:1 -nostats"))
    }

    func testMetadataAndThumbnailFlagsRespectJobToggles() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.embedMetadata = false
        job.embedThumbnail = false

        let plan = CommandBuilder().build(job: job, tools: tools)

        XCTAssertFalse(plan.args.contains("--embed-metadata"))
        XCTAssertFalse(plan.args.contains("--embed-thumbnail"))
    }

    func testChaptersSubtitleAndLiveFlagsMapToExpectedArguments() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.subtitleMode = .auto
        job.subtitleLanguage = "en"
        job.embedSubtitles = true
        job.chaptersMode = .split
        job.liveFromStart = true
        job.waitForVideoSeconds = 45

        let plan = CommandBuilder().build(job: job, tools: tools)

        XCTAssertTrue(plan.args.contains("--embed-subs"))
        XCTAssertTrue(plan.args.contains("--split-chapters"))
        XCTAssertTrue(plan.args.contains("--live-from-start"))
        XCTAssertTrue(plan.args.contains("--wait-for-video"))
        XCTAssertTrue(plan.args.contains("45"))
    }

    func testPlanAddsDeterministicTempPathForJob() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        let jobID = UUID(uuidString: "A9CE4B8A-4AC2-4FEA-B1BA-9E15250D8FC3")!
        let job = DownloadJob(id: jobID, urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])

        let plan = CommandBuilder().build(job: job, tools: tools)

        guard let pathsArg = plan.args.firstIndex(of: "-P"), plan.args.indices.contains(pathsArg + 1) else {
            XCTFail("Missing temp path argument")
            return
        }
        let tempArg = plan.args[pathsArg + 1]
        XCTAssertTrue(tempArg.hasPrefix("temp:"))
        XCTAssertTrue(tempArg.contains("/YTDownloaderBar/tmp/\(jobID.uuidString)"))
    }

    func testMultiProcessFallbackWithoutConcurrentDownloads() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        job.playlistMode = .full
        job.concurrentDownloads = 4

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.useMultiProcess)
        XCTAssertFalse(plan.useConcurrentDownloads)
        XCTAssertFalse(plan.args.contains("--concurrent-downloads"))
    }

    func testSupportsConcurrentDownloadsTimesOutForHungHelpProbe() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub-hang-help"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
        job.playlistMode = .full
        job.concurrentDownloads = 4

        let start = Date()
        let plan = CommandBuilder().build(job: job, tools: tools)
        let elapsed = Date().timeIntervalSince(start)

        XCTAssertFalse(plan.useConcurrentDownloads)
        XCTAssertTrue(plan.useMultiProcess)
        XCTAssertLessThan(elapsed, 5.0)
    }

    func testAndroidWorkaroundAddsAndroidExtractorArgsWithoutCookies() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=test123"])
        job.compatibility = .androidWorkaround
        job.authMode = .none

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let extractorArgIndex = plan.args.firstIndex(of: "--extractor-args"),
              plan.args.indices.contains(extractorArgIndex + 1) else {
            XCTFail("Expected extractor args for android workaround")
            return
        }
        XCTAssertEqual(plan.args[extractorArgIndex + 1], "youtube:player_client=android")
    }

    func testCookiesFileAuthAddsCookiesFlag() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=test123"])
        job.authMode = .cookiesFile
        job.cookiesFilePath = "/tmp/cookies.txt"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let cookiesIndex = plan.args.firstIndex(of: "--cookies"),
              plan.args.indices.contains(cookiesIndex + 1) else {
            XCTFail("Expected --cookies argument")
            return
        }
        XCTAssertEqual(plan.args[cookiesIndex + 1], "/tmp/cookies.txt")
    }

    func testAutoRenameWithoutExtTemplateAppendsSuffixAtEnd() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=test123"])
        job.outputConflictPolicy = .autoRename
        job.outputTemplate = "%(title)s"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let outputIndex = plan.args.firstIndex(of: "-o"),
              plan.args.indices.contains(outputIndex + 1) else {
            XCTFail("Expected output template argument")
            return
        }
        let output = plan.args[outputIndex + 1]
        XCTAssertTrue(output.contains("%(title)s ["))
        XCTAssertFalse(output.contains(".%(ext)s"))
    }

    func testProxyWithExistingSchemeIsPassedThroughWithoutModification() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=test123"])
        job.proxyType = .http
        job.proxyAddress = "socks5://proxy.example:5555"
        job.proxyPort = 9999
        job.proxyUser = "ignored"
        job.proxyPassword = "ignored"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let proxyIndex = plan.args.firstIndex(of: "--proxy"),
              plan.args.indices.contains(proxyIndex + 1) else {
            XCTFail("Expected proxy argument")
            return
        }
        XCTAssertEqual(plan.args[proxyIndex + 1], "socks5://proxy.example:5555")
    }

    func testSubtitleAllAddsWriteSubsAndAllSubsFlags() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=test123"])
        job.subtitleMode = .all
        job.embedSubtitles = true

        let plan = CommandBuilder().build(job: job, tools: tools)
        XCTAssertTrue(plan.args.contains("--write-subs"))
        XCTAssertTrue(plan.args.contains("--all-subs"))
        XCTAssertTrue(plan.args.contains("--embed-subs"))
    }

    func testCustomFormatSelectorAndSortAreEmitted() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com/video"])
        job.customFormatSelector = "137+140"
        job.customFormatSort = "res,br"

        let plan = CommandBuilder().build(job: job, tools: tools)
        guard let formatIndex = plan.args.firstIndex(of: "-f"),
              plan.args.indices.contains(formatIndex + 1) else {
            XCTFail("Expected format selector")
            return
        }
        XCTAssertEqual(plan.args[formatIndex + 1], "137+140")
        guard let sortIndex = plan.args.firstIndex(of: "-S"),
              plan.args.indices.contains(sortIndex + 1) else {
            XCTFail("Expected sort selector")
            return
        }
        XCTAssertEqual(plan.args[sortIndex + 1], "res,br")
    }

    func testCustomHeadersRespectHeaderPolicy() {
        let tools = ToolPaths(
            ytDlp: executableURL(named: "yt-dlp-stub"),
            ffmpeg: nil,
            aria2c: nil
        )
        var job = DownloadJob(urls: ["https://example.com/video"])
        job.customHTTPHeaders = "User-Agent: TestAgent\\nAuthorization: Bearer abc\\nCookie: a=b\\nX-Custom: 1"
        job.networkHeaderPolicy = .allowAuthorization

        let plan = CommandBuilder().build(job: job, tools: tools)
        let headers = zip(plan.args, plan.args.dropFirst())
            .filter { $0.0 == "--add-header" }
            .map(\.1)

        XCTAssertTrue(headers.contains("User-Agent: TestAgent"))
        XCTAssertTrue(headers.contains("Authorization: Bearer abc"))
        XCTAssertTrue(headers.contains("X-Custom: 1"))
        XCTAssertFalse(headers.contains(where: { $0.lowercased().contains("cookie:") }))
    }
}
