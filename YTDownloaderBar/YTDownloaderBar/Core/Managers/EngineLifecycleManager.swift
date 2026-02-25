//
//  EngineLifecycleManager.swift
//  YTDownloaderBar
//
//  Created by Gemini CLI on 2/21/26.
//

import Foundation
import Combine

/// Manages the update lifecycle of yt-dlp, FFmpeg, and other dependencies.
@MainActor
class EngineLifecycleManager: ObservableObject {
    
    // MARK: - Dependencies
    private let toolLocator: ToolLocator
    private let installService: EngineInstallCoordinator
    private let updateService: EngineUpdateService
    private let verifier: EngineManifestVerifier
    
    @Published var isCheckingForUpdates: Bool = false
    @Published var updateAvailable: EngineRelease? = nil
    
    init(toolLocator: ToolLocator, installService: EngineInstallCoordinator, updateService: EngineUpdateService, verifier: EngineManifestVerifier) {
        self.toolLocator = toolLocator
        self.installService = installService
        self.updateService = updateService
        self.verifier = verifier
    }
    
    // MARK: - Public Methods
    
    func checkForUpdates() async {
        isCheckingForUpdates = true
        defer { isCheckingForUpdates = false }
        
        do {
            let release = try await updateService.checkLatestRelease()
            if let release = release, let current = try? toolLocator.ytDlpVersion(), release.version > current {
                self.updateAvailable = release
            }
        } catch {
            print("Update check failed: \(error)")
        }
    }
    
    func installUpdate(_ release: EngineRelease) async throws {
        // Verify signature
        try verifier.verify(release: release)
        
        // Install
        try await installService.install(release: release)
        
        // Validate new version works
        if !(try await toolLocator.validateInstallation()) {
            throw EngineUpdateError.validationFailed
        }
        
        self.updateAvailable = nil
    }
}
