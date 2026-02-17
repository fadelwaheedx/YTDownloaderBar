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
        signalExp.expectedFulfillmentCount = 2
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

        DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) {
            runner.cancel()
        }

        wait(for: [signalExp, completionExp], timeout: 8.0)
        signalLock.lock()
        let firstTwo = Array(observedSignals.prefix(2))
        let third = observedSignals.count > 2 ? observedSignals[2] : nil
        signalLock.unlock()

        XCTAssertEqual(firstTwo, [.interrupt, .terminate])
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
}
