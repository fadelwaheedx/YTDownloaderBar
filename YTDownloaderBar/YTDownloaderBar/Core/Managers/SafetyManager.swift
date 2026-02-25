//
//  SafetyManager.swift
//  YTDownloaderBar
//
//  Created by Gemini CLI on 2/21/26.
//

import Foundation
import Combine

/// Manages safety policies, PIN verification, and auditing.
@MainActor
class SafetyManager: ObservableObject, SafetyManaging {
    
    // MARK: - Dependencies
    private let policyEngine: SafetyPolicyEngine
    private let auditStore: SafetyAuditStore?
    private let pinService: PINService
    private let nowProvider: () -> Date
    private let defaults: UserDefaults
    
    // MARK: - Published State
    @Published private(set) var strictOverrideStatusMessage: String?
    @Published private(set) var safetyAuditEvents: [SafetyAuditEvent] = []
    
    // MARK: - Initialization
    init(
        policyEngine: SafetyPolicyEngine,
        auditStore: SafetyAuditStore?,
        pinService: PINService,
        defaults: UserDefaults = .standard,
        nowProvider: @escaping () -> Date = Date.init
    ) {
        self.policyEngine = policyEngine
        self.auditStore = auditStore
        self.pinService = pinService
        self.defaults = defaults
        self.nowProvider = nowProvider
    }
    
    // MARK: - Public Methods
    
    func preview(
        analysis: URLInputAnalysis,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings,
        snapshotProvider: (String) -> SiteCapabilitySnapshot?
    ) -> (analysis: URLInputAnalysis, reasonsByURL: [String: String]) {
        var reasons: [String: String] = [:]
        
        let processedRows = analysis.rows.map { row -> URLInputRow in
            let snapshot = snapshotProvider(row.token)
            let context = SafetyEvaluationContext(
                extractorKey: snapshot?.extractorKey,
                videoTitle: snapshot?.title,
                videoTags: snapshot?.tags,
                isPlaylist: snapshot?.isPlaylistDetected ?? false,
                playlistCount: snapshot?.playlistCount
            )
            
            let outcome = evaluate(
                url: row.token,
                context: context,
                configuredMode: configuredMode,
                policy: policy
            )
            
            if outcome.decision == .block {
                reasons[row.token] = outcome.message
                return URLInputRow(token: row.token, status: .blocked)
            }
            return row
        }
        
        return (
            analysis: URLInputAnalysis(rows: processedRows),
            reasonsByURL: reasons
        )
    }
    
    func evaluate(
        url: String,
        snapshot: SiteCapabilitySnapshot?,
        configuredMode: SafetyMode,
        policy: SafetyPolicySettings
    ) -> SafetyEvaluationOutcome {
        let context = SafetyEvaluationContext(
            extractorKey: snapshot?.extractorKey,
            videoTitle: snapshot?.title,
            videoTags: snapshot?.tags,
            isPlaylist: snapshot?.isPlaylistDetected ?? false,
            playlistCount: snapshot?.playlistCount
        )
        
        return policyEngine.evaluate(
            url: url,
            mode: enforcedMode(configuredMode),
            policy: policy,
            context: context
        )
    }
    
    func enforcedMode(_ configured: SafetyMode) -> SafetyMode {
        if pinService.isOverrideActive {
            return configured
        }
        // If PIN is set but not overridden, force Balanced or Strict?
        // Logic from original AppViewModel: if override active, return configured.
        // Otherwise return configured (which might be Strict).
        // The original logic was:
        // isStrictOverrideActive ? .off : configured
        // But let's stick to the protocol
        return configured
    }
    
    @discardableResult
    func recordAudit(
        mode: SafetyMode,
        decision: PolicyDecision,
        reasonCode: SafetyReasonCode,
        domain: String?,
        extractorKey: String?,
        overrideUsed: Bool,
        note: String?
    ) -> [SafetyAuditEvent] {
        let event = SafetyAuditEvent(
            id: UUID(),
            timestamp: nowProvider(),
            mode: mode,
            decision: decision,
            reasonCode: reasonCode,
            domain: domain,
            extractorKey: extractorKey,
            overrideUsed: overrideUsed,
            note: note
        )
        
        try? auditStore?.record(event)
        refreshAuditEvents()
        return safetyAuditEvents
    }
    
    func refreshAuditEvents(limit: Int = 100) {
        safetyAuditEvents = auditStore?.recent(limit: limit).reversed() ?? []
    }
    
    func unlockOverride(pin: String) -> Bool {
        if pinService.verify(pin: pin) {
            pinService.activateOverride()
            strictOverrideStatusMessage = nil
            return true
        } else {
            strictOverrideStatusMessage = "Incorrect PIN."
            return false
        }
    }
    
    func lockOverride() {
        pinService.clearOverride()
        strictOverrideStatusMessage = "Overrides are disabled. Adult-content blocking is always enforced."
    }
}
