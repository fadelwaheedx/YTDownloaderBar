import Foundation

enum InstallerUIState: Equatable {
    case hidden
    case missingRequired([String])
    case advisoryOptional([String])
    case installing
    case partialRequired([String])
    case failed(String)
}

enum InstallState: Equatable {
    case idle
    case running
    case partial([String])
    case failed(String)
}

enum InstallerActionSet: Equatable {
    case hidden
    case blockingRequired
    case advisoryOptional
}

struct DownloadUIState: Equatable {
    enum Phase: String {
        case idle
        case preparing
        case downloading
        case postProcessing
        case paused
        case canceling
        case success
        case error
        case canceled
    }

    var phase: Phase
    var progress: Double
    var eta: String
    var speed: String
    var lastLine: String
    var isCancelable: Bool
    var phaseText: String

    static let idle = DownloadUIState(
        phase: .idle,
        progress: 0,
        eta: "",
        speed: "",
        lastLine: "",
        isCancelable: false,
        phaseText: "Idle"
    )
}

struct DownloadDetailsConnectionRow: Identifiable, Equatable {
    let id: Int
    let index: Int
    let status: String
}

struct DownloadDetailsViewModel {
    let jobID: UUID
    let title: String
    let status: String
    let percent: Double
    let downloadedBytes: Int64
    let totalBytes: Int64
    let speedBps: Int64
    let etaSec: Int?
    let fileSizeDisplay: String
    let fileName: String
    let finalFilePath: String?
    let sourceURL: String
    let resumable: Bool
    let connectionsCount: Int
    let segments: [Double]
    let connectionRows: [DownloadDetailsConnectionRow]
    let showCompletionDialog: Bool
    let bandwidthLimitKBps: Int
    let rememberOnResume: Bool
    let canPause: Bool
    let canResume: Bool
    let canCancel: Bool
    let pauseOrResumeLabel: String
}

struct MenuBarGlanceState: Equatable {
    enum Phase: Equatable {
        case idle
        case downloading
        case blocked
        case needsAttention
    }

    var phase: Phase
    var shortText: String
    var detailText: String
    var recoveryTitle: String?

    static let idle = MenuBarGlanceState(
        phase: .idle,
        shortText: "Idle",
        detailText: "Idle",
        recoveryTitle: nil
    )
}

enum InstallDiagnosticLevel: String {
    case info
    case warning
    case error
}

struct InstallDiagnosticEntry: Equatable, Identifiable {
    let id = UUID()
    let level: InstallDiagnosticLevel
    let timestamp: Date
    let message: String
    let suggestedAction: String?
}

struct LocalRecommendation: Equatable {
    let preset: SmartPreset
    let mediaType: MediaType
    let outputFolder: String
    let reason: String
    let sampleSize: Int
}

struct PanelVisibilityInput: Equatable {
    var mode: AppMode
    var capabilities: SiteCapabilitySnapshot
    var showAdvanced: Bool
    var showAuthAdvanced: Bool
    var forcePlaylistUI: Bool
    var hasAria2c: Bool
}

struct PanelVisibility: Equatable {
    let showSiteCard: Bool
    let showPlaylistPanel: Bool
    let showAdvancedDrawer: Bool
    let showFormatPanel: Bool
    let showSubtitlesPanel: Bool
    let showChaptersPanel: Bool
    let showMetadataPanel: Bool
    let showLivePanel: Bool
    let showAuthPanel: Bool
    let showNetworkPanel: Bool
    let showAria2Toggle: Bool

    init(input: PanelVisibilityInput) {
        let cap = input.capabilities
        let isPro = input.mode == .pro || ProcessInfo.processInfo.arguments.contains("--uitest-pro-mode")
        let advancedEnabled = isPro && input.showAdvanced

        showSiteCard = true
        showPlaylistPanel = cap.isPlaylistDetected || (isPro && input.forcePlaylistUI)
        showAdvancedDrawer = isPro
        showFormatPanel = advancedEnabled && cap.hasFormats
        showSubtitlesPanel = advancedEnabled && (cap.hasSubtitles || cap.hasAutoCaptions)
        showChaptersPanel = advancedEnabled && cap.hasChapters
        showMetadataPanel = (isPro && advancedEnabled && (cap.hasThumbnails || cap.hasMetadataFields)) || (!isPro && (cap.hasThumbnails || cap.hasMetadataFields))
        showLivePanel = cap.isLive
        showAuthPanel = isPro && (cap.authLikelyRequired || input.showAuthAdvanced)
        showNetworkPanel = advancedEnabled
        showAria2Toggle = advancedEnabled && input.hasAria2c
    }
}
