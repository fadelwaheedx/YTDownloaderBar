//
//  JobCoordinatorTests.swift
//  YTDownloaderBarTests
//
//  Created by Gemini CLI on 2/21/26.
//

import XCTest
@testable import YT_Downloader

@MainActor
final class JobCoordinatorTests: XCTestCase {
    
    var jobStore: DownloadJobStore!
    var queueScheduler: QueueScheduler!
    var runner: Runner!
    var toolLocator: ToolLocator!
    var engineInstallCoordinator: EngineInstallCoordinator!
    var logWriter: LogWriter!
    var coordinator: JobCoordinator!
    
    override func setUp() {
        super.setUp()
        // Use in-memory DB or temp file for testing
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("jobs.sqlite")
        try? FileManager.default.removeItem(at: tempURL)
        
        jobStore = try! DownloadJobStore(databaseURL: tempURL)
        queueScheduler = QueueScheduler(store: jobStore)
        runner = Runner()
        toolLocator = ToolLocator()
        engineInstallCoordinator = EngineInstallCoordinator()
        
        // Mock LogWriter if possible, otherwise use a temp file
        let logURL = FileManager.default.temporaryDirectory.appendingPathComponent("test.log")
        logWriter = try! LogWriter(logURL: logURL)
        
        coordinator = JobCoordinator(
            jobStore: jobStore,
            queueScheduler: queueScheduler,
            runner: runner,
            toolLocator: toolLocator,
            engineInstallCoordinator: engineInstallCoordinator,
            logWriter: logWriter
        )
    }
    
    func testEnqueueAddsJob() async throws {
        let urls = ["https://example.com/video"]
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .manual
        
        try await coordinator.enqueue(urls: urls, settings: settings)
        
        XCTAssertEqual(coordinator.queuedJobs.count, 1)
        XCTAssertEqual(coordinator.queuedJobs.first?.urls.first, urls.first)
    }
    
    func testCancelRemovesFromQueue() async throws {
        let urls = ["https://example.com/video"]
        var settings = SettingsModel.default()
        settings.jobStartPolicy = .manual
        
        try await coordinator.enqueue(urls: urls, settings: settings)
        
        guard let jobID = coordinator.queuedJobs.first?.id else {
            XCTFail("No job queued")
            return
        }
        
        await coordinator.cancel(jobID: jobID)
        
        XCTAssertEqual(coordinator.queuedJobs.count, 0)
        // Ideally check if it moved to canceled/failed list if we track them in coordinator
    }
}
