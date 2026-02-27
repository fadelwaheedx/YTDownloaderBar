import XCTest
@testable import YT_Downloader

final class RunnerIntegrationTests: XCTestCase {
    private func executableURL(named: String) -> URL {
        TestExecutableFixture.make(named: named)
    }

    private func makeLogURL(_ name: String) -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("yt-dlp-\(name)-\(UUID().uuidString).log")
    }

    func testRunnerUITestSimulationSuccess() {
        let runner = Runner(processArgumentsProvider: { ["--uitest"] })
        let tools = ToolPaths(ytDlp: URL(fileURLWithPath: "/usr/bin/false"), ffmpeg: nil, aria2c: nil)
        let exp = expectation(description: "simulate-success")

        var job = DownloadJob(urls: ["https://example.com/video"])
        job.outputFolder = NSTemporaryDirectory()
        runner.run(job: job, tools: tools, logURL: makeLogURL("simulate-success")) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 4.0)
        XCTAssertEqual(runner.state, .success)
        XCTAssertEqual(runner.activityPhase, .postProcessing)
        XCTAssertEqual(runner.progressPercent, 100)
    }

    func testRunnerUITestSimulationPause() {
        let runner = Runner(processArgumentsProvider: { ["--uitest"] })
        let tools = ToolPaths(ytDlp: URL(fileURLWithPath: "/usr/bin/false"), ffmpeg: nil, aria2c: nil)
        let exp = expectation(description: "simulate-pause")

        var job = DownloadJob(urls: ["https://example.com/video"])
        job.outputFolder = NSTemporaryDirectory()
        var code: Int?
        runner.run(job: job, tools: tools, logURL: makeLogURL("simulate-pause")) { result in
            if case .failure(let error) = result {
                code = (error as NSError).code
            }
            exp.fulfill()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            runner.pause()
        }

        wait(for: [exp], timeout: 3.0)
        XCTAssertEqual(code, 3)
        XCTAssertEqual(runner.state, .paused)
    }

    func testRunnerUITestSimulationCancel() {
        let runner = Runner(processArgumentsProvider: { ["--uitest"] })
        let tools = ToolPaths(ytDlp: URL(fileURLWithPath: "/usr/bin/false"), ffmpeg: nil, aria2c: nil)
        let exp = expectation(description: "simulate-cancel")

        var job = DownloadJob(urls: ["https://example.com/video"])
        job.outputFolder = NSTemporaryDirectory()
        var code: Int?
        runner.run(job: job, tools: tools, logURL: makeLogURL("simulate-cancel")) { result in
            if case .failure(let error) = result {
                code = (error as NSError).code
            }
            exp.fulfill()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            runner.cancel()
        }

        wait(for: [exp], timeout: 3.0)
        XCTAssertEqual(code, 2)
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerUITestSlowSimulationUsesSmallProgressSteps() {
        let runner = Runner(processArgumentsProvider: { ["--uitest", "--uitest-slow-run"] })
        let tools = ToolPaths(ytDlp: URL(fileURLWithPath: "/usr/bin/false"), ffmpeg: nil, aria2c: nil)
        let progressObserved = expectation(description: "slow-progress-observed")
        let done = expectation(description: "slow-cancel-done")

        var job = DownloadJob(urls: ["https://example.com/video"])
        job.outputFolder = NSTemporaryDirectory()
        runner.run(job: job, tools: tools, logURL: makeLogURL("simulate-slow")) { _ in
            done.fulfill()
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
            XCTAssertGreaterThan(runner.progressPercent, 0)
            XCTAssertLessThanOrEqual(runner.progressPercent, 15)
            progressObserved.fulfill()
            runner.cancel()
        }

        wait(for: [progressObserved, done], timeout: 4.0)
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerSuccess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "run")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("success")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.state, .success)
        XCTAssertTrue(runner.progressPercent > 0)
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("[download]"))
    }

    func testRunnerFailure() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "failure")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=force-fail"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("failure")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .success = result {
                XCTFail("expected failure")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.state, .error)
    }

    func testRunnerCancelSingleProcess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "cancel-single")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("cancel-single")

        runner.run(job: job, tools: tools, logURL: logURL) { _ in
            exp.fulfill()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) {
            runner.cancel()
        }

        wait(for: [exp], timeout: 8.0)
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerTransitionsToCancelingBeforeCanceled() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "canceling-transition")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("canceling-transition")

        runner.run(job: job, tools: tools, logURL: logURL) { _ in
            exp.fulfill()
        }

        Thread.sleep(forTimeInterval: 0.2)
        runner.cancel()
        XCTAssertEqual(runner.state, .canceling)

        wait(for: [exp], timeout: 8.0)
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerCancelEscalatesInterruptTerminateKillInOrder() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-ignore-signals"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        runner.cancelTerminateDelay = 0.05
        runner.cancelKillDelay = 0.1

        let completionExp = expectation(description: "cancel-escalation-completion")
        let signalExp = expectation(description: "cancel-escalation-signals")
        signalExp.expectedFulfillmentCount = 1
        signalExp.assertForOverFulfill = false

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=ignore-signals"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("cancel-escalation")

        var observedSignals = [Runner.CancellationSignal]()
        let signalLock = NSLock()
        runner.cancellationSignalObserver = { signal, _ in
            signalLock.lock()
            observedSignals.append(signal)
            signalLock.unlock()
            signalExp.fulfill()
        }

        runner.run(job: job, tools: tools, logURL: logURL) { _ in
            completionExp.fulfill()
        }

        DispatchQueue.global().asyncAfter(deadline: .now() + 0.4) {
            runner.cancel()
        }

        wait(for: [signalExp, completionExp], timeout: 8.0)
        signalLock.lock()
        let first = observedSignals.first
        let second = observedSignals.count > 1 ? observedSignals[1] : nil
        let third = observedSignals.count > 2 ? observedSignals[2] : nil
        signalLock.unlock()

        XCTAssertEqual(first, .interrupt)
        if let second {
            XCTAssertEqual(second, .terminate)
        }
        if let third {
            XCTAssertEqual(third, .kill)
        }
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerPauseSingleProcess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "pause-single")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("pause-single")
        var completionError: NSError?

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                completionError = error as NSError
            } else {
                XCTFail("expected pause failure")
            }
            exp.fulfill()
        }

        Thread.sleep(forTimeInterval: 0.2)
        runner.pause()

        wait(for: [exp], timeout: 8.0)
        XCTAssertEqual(runner.state, .paused)
        XCTAssertEqual(completionError?.code, 3)
    }

    func testRunnerMultiProcessSuccess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-success")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-slow"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        let logURL = makeLogURL("multi-success")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 15.0)
        XCTAssertEqual(runner.state, .success)
    }

    func testRunnerMultiProcessFailure() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-failure")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-fail"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        let logURL = makeLogURL("multi-failure")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .success = result {
                XCTFail("expected failure")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 15.0)
        XCTAssertEqual(runner.state, .error)
    }

    func testRunnerMultiProcessCancel() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-cancel")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-slow"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        let logURL = makeLogURL("multi-cancel")

        runner.run(job: job, tools: tools, logURL: logURL) { _ in
            exp.fulfill()
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) {
            runner.cancel()
        }

        wait(for: [exp], timeout: 15.0)
        XCTAssertEqual(runner.state, .canceled)
    }

    func testRunnerBackgroundModeSuppressesLiveProgress() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "background-mode")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        job.runInBackground = true
        let logURL = makeLogURL("background")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.progressPercent, 0)
        XCTAssertEqual(runner.state, .success)
    }

    func testRunnerRedactsOutputWhenPersonalInfoHidden() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "redacted-output")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        job.hidePersonalInformation = true
        let logURL = makeLogURL("redacted-output")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.state, .success)
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("[redacted output]"))
        XCTAssertFalse(logText.contains("https://www.youtube.com/watch?v=0X-b60JjHU8"))
        XCTAssertFalse(logText.contains("[download]"))
        XCTAssertTrue(
            runner.lastLine.contains("redacted") ||
            runner.lastLine.contains("progress updated")
        )
    }

    func testRunnerBackgroundModeRedactsRawLinesWhenPersonalInfoHidden() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "background-redacted")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        job.outputFolder = NSTemporaryDirectory()
        job.runInBackground = true
        job.hidePersonalInformation = true
        let logURL = makeLogURL("background-redacted")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.state, .success)
        XCTAssertEqual(runner.lastLine, "Background output redacted.")
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("[redacted output]"))
    }

    func testRunnerParsesStructuredPrefixedProgressEvents() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "prefixed-events")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=prefixed-events"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("prefixed-events")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 5.0)
        XCTAssertEqual(runner.state, .success)
        XCTAssertEqual(runner.activityPhase, .postProcessing)
        XCTAssertEqual(runner.progressPercent, 25.0, accuracy: 0.001)
        XCTAssertEqual(runner.eta, "4")
        XCTAssertEqual(runner.speed, "262144")
        XCTAssertTrue(runner.lastLine.contains("after_move:FILE="))
    }

    func testRunnerMultiProcessIgnoresPlaylistStderrNoise() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-stderr-noise")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-stderr"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 2
        let logURL = makeLogURL("multi-stderr-noise")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 12.0)
        XCTAssertEqual(runner.state, .success)
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertFalse(logText.contains("Failed to list playlist"))
    }

    func testRunnerMultiProcessFallsBackToSingleWhenFlatPlaylistIsEmptyForSingleURL() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-empty-fallback")

        var job = DownloadJob(urls: ["https://download.samplelib.com/mp4/sample-5s.mp4?stub=playlist-empty"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        let logURL = makeLogURL("multi-empty-fallback")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 12.0)
        XCTAssertEqual(runner.state, .success)
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("falling back to single-item no-playlist mode"))
        XCTAssertFalse(logText.contains("No playlist items"))
    }

    func testRunnerSingleProcessRetriesWithoutPlaylistWhenRangeFailsForSingleURL() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "single-playlist-range-fallback")

        var job = DownloadJob(urls: ["https://example.com/video?stub=playlist-selection-fail"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .range
        job.playlistStart = 5
        job.playlistEnd = 5
        job.concurrentDownloads = 1
        let logURL = makeLogURL("single-playlist-range-fallback")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 8.0)
        XCTAssertEqual(runner.state, .success)
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("Single-run failed for non-playlist URL in playlist mode; retrying with --no-playlist."))
    }

    func testRunnerBackgroundModeMultiProcessLogRemainsReadable() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "background-multi-readable")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-slow"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        job.runInBackground = true
        let logURL = makeLogURL("background-multi-readable")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 20.0)
        XCTAssertEqual(runner.state, .success)

        let logText = (try? String(contentsOf: logURL)) ?? ""
        let lines = logText.split(separator: "\n").map(String.init)
        XCTAssertFalse(lines.isEmpty)
        XCTAssertGreaterThan(lines.filter { $0.contains("[download]") }.count, 0)
        XCTAssertFalse(logText.contains("\u{0}"))
    }

    func testRunnerSingleProcessFlushesTailOutputAtEOF() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "single-eof-tail")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=eof-tail"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("single-eof-tail")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 8.0)
        XCTAssertEqual(runner.state, .success)
        XCTAssertEqual(runner.lastLine, "TAIL_NO_NEWLINE_MARKER")
        let logText = (try? String(contentsOf: logURL)) ?? ""
        XCTAssertTrue(logText.contains("TAIL_NO_NEWLINE_MARKER"))
    }

    func testRunnerMultiProcessStopsSchedulingWhenFailureRateIsHigh() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-failure-early-stop")

        var job = DownloadJob(urls: ["https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw&stub=playlist-burst-fail"])
        job.outputFolder = NSTemporaryDirectory()
        job.playlistMode = .full
        job.concurrentDownloads = 3
        let logURL = makeLogURL("multi-failure-early-stop")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .success = result {
                XCTFail("expected failure")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 20.0)
        XCTAssertEqual(runner.state, .error)

        let logText = (try? String(contentsOf: logURL)) ?? ""
        let startedItems = logText.split(separator: "\n").filter { $0.contains("BEGIN-ITEM") }
        XCTAssertFalse(startedItems.isEmpty)
        XCTAssertLessThan(startedItems.count, 12)
        XCTAssertTrue(logText.contains("Early stop"))
    }

    func testRunnerThrottlesProgressStateUpdates() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        runner.progressUpdateMinimumInterval = 0.1

        let exp = expectation(description: "throttle-progress-updates")
        var updateCount = 0
        let countLock = NSLock()
        runner.progressStateDidUpdate = {
            countLock.lock()
            updateCount += 1
            countLock.unlock()
        }

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=burst-progress"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("throttle-progress-updates")

        runner.run(job: job, tools: tools, logURL: logURL) { result in
            if case .failure(let error) = result {
                XCTFail("unexpected failure: \(error)")
            }
            exp.fulfill()
        }

        wait(for: [exp], timeout: 10.0)
        countLock.lock()
        let observed = updateCount
        countLock.unlock()

        XCTAssertEqual(runner.state, .success)
        XCTAssertLessThanOrEqual(observed, 10, "Expected throttled progress updates, got \(observed)")
    }

    func testRunnerWatchdogTracksAndClearsActivePID() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let started = expectation(description: "watchdog-tracked-pid")
        let completed = expectation(description: "watchdog-run-completed")

        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&stub=slow-item"])
        job.outputFolder = NSTemporaryDirectory()
        let logURL = makeLogURL("watchdog-tracked-pid")

        runner.run(job: job, tools: tools, logURL: logURL) { _ in
            completed.fulfill()
        }

        DispatchQueue.global().async {
            let deadline = Date().addingTimeInterval(2.0)
            while Date() < deadline {
                if runner.watchdogTrackedPIDCount > 0 {
                    started.fulfill()
                    return
                }
                usleep(50_000)
            }
        }

        wait(for: [started], timeout: 3.0)
        runner.cancel()
        wait(for: [completed], timeout: 8.0)
        XCTAssertEqual(runner.watchdogTrackedPIDCount, 0)
    }
}
