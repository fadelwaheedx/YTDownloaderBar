//
//  JobCoordinator.swift
//  YTDownloaderBar
//
//  Created by Gemini CLI on 2/21/26.
//

import Foundation
import Combine

/// Manages the download queue, job states, and execution scheduling.
@MainActor
class JobCoordinator: ObservableObject {
    
    // MARK: - Published State
    @Published private(set) var activeJobs: [DownloadJob] = []
    @Published private(set) var queuedJobs: [DownloadJob] = []
    @Published private(set) var completedJobs: [DownloadJob] = []
    @Published private(set) var failedJobs: [DownloadJob] = []
    
    // MARK: - Dependencies
    private let jobStore: DownloadJobStore
    private let queueScheduler: QueueScheduler
    private let runner: Runner
    private let toolLocator: ToolLocator
    private let engineInstallCoordinator: EngineInstallCoordinator
    private let logWriter: LogWriter
    
    // MARK: - Initialization
    init(
        jobStore: DownloadJobStore,
        queueScheduler: QueueScheduler,
        runner: Runner,
        toolLocator: ToolLocator,
        engineInstallCoordinator: EngineInstallCoordinator,
        logWriter: LogWriter
    ) {
        self.jobStore = jobStore
        self.queueScheduler = queueScheduler
        self.runner = runner
        self.toolLocator = toolLocator
        self.engineInstallCoordinator = engineInstallCoordinator
        self.logWriter = logWriter
        
        // Load initial state
        Task { await loadJobs() }
    }
    
    // MARK: - Queue Operations
    
    func enqueue(urls: [String], settings: SettingsModel) async throws {
        // Create job using Factory
        let job = JobFactory.makeJob(urls: urls, settings: settings)
        
        // Persist
        try jobStore.enqueue(job)
        try queueScheduler.enqueue(job)
        
        // Update local state
        queuedJobs.append(job)
        
        // Schedule execution if policy allows
        if settings.jobStartPolicy == .autoAfterValidation {
            await scheduleNextJob()
        }
    }
    
    func cancel(jobID: UUID) async {
        // Check active jobs
        if let index = activeJobs.firstIndex(where: { $0.id == jobID }) {
            let job = activeJobs[index]
            runner.cancel() // Cancel currently running job
            
            // Update state
            await handleCompletion(jobID: jobID, status: .canceled)
            return
        }
        
        // Check queued jobs
        if let index = queuedJobs.firstIndex(where: { $0.id == jobID }) {
            var job = queuedJobs[index]
            job.lifecycleState = .canceled
            queuedJobs.remove(at: index)
            try? queueScheduler.markCanceled(jobID: jobID)
            return
        }
    }
    
    // MARK: - Private Helpers
    
    private func loadJobs() async {
        do {
            let jobs = try jobStore.fetchPendingJobs().map { $0.job }
            self.activeJobs = jobs.filter { $0.lifecycleState == .downloading || $0.lifecycleState == .preparing }
            self.queuedJobs = jobs.filter { $0.lifecycleState == .queued }
            
            // Completed/Failed aren't usually fetched as "Pending", but we track active session history
            // We might need a separate fetch for history if we want to show it,
            // but for Coordinator logic, we mostly care about what's next.
        } catch {
            print("Failed to load jobs: \(error)")
        }
    }
    
    private func scheduleNextJob() async {
        guard activeJobs.isEmpty, let nextJob = queuedJobs.first else { return }
        
        // Move to active
        queuedJobs.removeFirst()
        var job = nextJob
        job.lifecycleState = .preparing
        activeJobs.append(job)
        
        // Resolve tools
        do {
            let tools = try resolveToolPaths()
            try queueScheduler.markPreparing(jobID: job.id)
            
            // Start download
            let logURL = logFileURL(for: job)
            
            runner.run(job: job, tools: tools, logURL: logURL) { [weak self] result in
                Task { [weak self] in
                    switch result {
                    case .success:
                        await self?.handleCompletion(jobID: job.id, status: .completed)
                    case .failure(let error):
                        await self?.handleCompletion(jobID: job.id, status: .failed, error: error)
                    }
                }
            }
        } catch {
            await handleCompletion(jobID: job.id, status: .failed, error: error)
        }
    }
    
    private func handleCompletion(jobID: UUID, status: DownloadJobLifecycleState, error: Error? = nil) async {
        if let index = activeJobs.firstIndex(where: { $0.id == jobID }) {
            var job = activeJobs.remove(at: index)
            job.lifecycleState = status
            
            if status == .completed {
                completedJobs.append(job)
                try? queueScheduler.markCompleted(jobID: jobID)
            } else if status == .failed {
                failedJobs.append(job)
                try? queueScheduler.markFailed(jobID: jobID, message: error?.localizedDescription ?? "Unknown error")
            } else if status == .canceled {
                failedJobs.append(job) // Or cancelled list
                try? queueScheduler.markCanceled(jobID: jobID)
            }
            
            // Trigger next
            await scheduleNextJob()
        }
    }
    
    private func resolveToolPaths() throws -> ToolPaths {
        // Simplified resolution logic logic from AppViewModel
        return try toolLocator.locate()
    }
    
    private func logFileURL(for job: DownloadJob) -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport
            .appendingPathComponent("YTDownloaderBar", isDirectory: true)
            .appendingPathComponent("logs", isDirectory: true)
            .appendingPathComponent(job.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("yt-dlp.log")
    }
}
