import Foundation

enum InstallerUIState: Equatable {
    case hidden
    case missing([String])
    case installing
    case partial([String])
    case failed(String)
}

struct DownloadUIState: Equatable {
    enum Phase: String {
        case idle
        case preparing
        case downloading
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

    static let idle = DownloadUIState(
        phase: .idle,
        progress: 0,
        eta: "",
        speed: "",
        lastLine: "",
        isCancelable: false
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
