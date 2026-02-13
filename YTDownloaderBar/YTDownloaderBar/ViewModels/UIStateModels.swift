import Foundation

enum InstallerUIState: Equatable {
    case hidden
    case missingRequired([String])
    case advisoryOptional([String])
    case installing
    case partialRequired([String])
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
