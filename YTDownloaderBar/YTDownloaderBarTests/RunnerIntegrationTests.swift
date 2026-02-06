import XCTest
@testable import YT_Downloader

final class RunnerIntegrationTests: XCTestCase {
    private func executableURL(named: String) -> URL {
        let testFile = URL(fileURLWithPath: #file)
        let url = testFile.deletingLastPathComponent()
            .appendingPathComponent("Resources")
            .appendingPathComponent(named)
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    private func makeLogURL(_ name: String) -> URL {
        URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("yt-dlp-\(name)-\(UUID().uuidString).log")
    }

    func testRunnerSuccess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "run")

        var job = DownloadJob(urls: ["https://example.com"])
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

        var job = DownloadJob(urls: ["https://example.com/force-fail"])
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

        var job = DownloadJob(urls: ["https://example.com/slow-item"])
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

    func testRunnerMultiProcessSuccess() {
        let tools = ToolPaths(ytDlp: executableURL(named: "yt-dlp-stub-no-concurrent"), ffmpeg: nil, aria2c: nil)
        let runner = Runner()
        let exp = expectation(description: "multi-success")

        var job = DownloadJob(urls: ["https://example.com/playlist-slow"])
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

        var job = DownloadJob(urls: ["https://example.com/playlist-fail"])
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

        var job = DownloadJob(urls: ["https://example.com/playlist-slow"])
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

        var job = DownloadJob(urls: ["https://example.com"])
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
}
