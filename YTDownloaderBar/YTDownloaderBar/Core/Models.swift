import Foundation

enum MediaType: String, Codable, CaseIterable {
    case videoWithAudio
    case audioOnly
}

enum VideoQuality: String, Codable, CaseIterable {
    case best
    case max1440
    case max1080
    case max720
    case max480
    case max360
}

enum CompatibilityPreset: String, Codable, CaseIterable {
    case `default`
    case appleCompatible
    case androidWorkaround
    case forceH264Recode
}

enum AudioFormat: String, Codable, CaseIterable {
    case mp3
    case m4a
    case opus
    case flac
}

enum PlaylistMode: String, Codable, CaseIterable {
    case single
    case full
    case range
}

enum SubtitleMode: String, Codable, CaseIterable {
    case none
    case auto
    case all
}

enum AuthMode: String, Codable, CaseIterable {
    case none
    case cookiesFromBrowser
    case cookiesFile
}

enum PerformanceProfile: String, Codable, CaseIterable {
    case balanced
    case highThroughput
    case batterySaver
    case custom
}

enum AppMode: String, Codable, CaseIterable {
    case casual
    case pro
}

enum JobStartPolicy: String, Codable, CaseIterable {
    case autoAfterValidation
    case manual
}

enum OutputConflictPolicy: String, Codable, CaseIterable {
    case skip
    case overwrite
    case autoRename
}

enum ProxyType: String, Codable, CaseIterable {
    case none
    case http
    case socks5
    case socks4
}

enum EngineChannel: String, Codable, CaseIterable {
    case stable
    case nightly
}

enum EngineUpdatePolicy: String, Codable, CaseIterable {
    case autoCheckPromptApply
    case manualCheck
}

enum SafetyMode: String, Codable, CaseIterable {
    case off
    case balanced
    case strictAllowlistOnly
}

enum PolicyDecision: String, Codable, CaseIterable {
    case allow
    case warn
    case block
}

enum CapabilityConfidence: String, Codable, CaseIterable {
    case high
    case medium
    case unknown
}

struct SiteCapabilitySnapshot: Codable, Equatable {
    var siteName: String?
    var extractorKey: String?
    var domain: String?
    var isPlaylistDetected: Bool
    var playlistCount: Int?
    var isLive: Bool
    var hasFormats: Bool
    var hasSeparateAV: Bool
    var hasSubtitles: Bool
    var hasAutoCaptions: Bool
    var hasChapters: Bool
    var hasThumbnails: Bool
    var hasMetadataFields: Bool
    var authLikelyRequired: Bool
    var confidence: CapabilityConfidence

    static let unknown = SiteCapabilitySnapshot(
        siteName: nil,
        extractorKey: nil,
        domain: nil,
        isPlaylistDetected: false,
        playlistCount: nil,
        isLive: false,
        hasFormats: false,
        hasSeparateAV: false,
        hasSubtitles: false,
        hasAutoCaptions: false,
        hasChapters: false,
        hasThumbnails: false,
        hasMetadataFields: false,
        authLikelyRequired: false,
        confidence: .unknown
    )
}

enum OutputContainer: String, Codable, CaseIterable {
    case mp4
    case mkv
}

enum OutputTranscodeMode: String, Codable, CaseIterable {
    case remux
    case recode
}

struct OutputRecipe: Codable, Equatable {
    var container: OutputContainer
    var transcodeMode: OutputTranscodeMode
    var extractAudio: Bool
    var extractedAudioFormat: AudioFormat

    static let defaultVideo = OutputRecipe(
        container: .mp4,
        transcodeMode: .remux,
        extractAudio: false,
        extractedAudioFormat: .m4a
    )

    static let defaultAudio = OutputRecipe(
        container: .mp4,
        transcodeMode: .remux,
        extractAudio: true,
        extractedAudioFormat: .mp3
    )
}

struct ClipboardMonitorSettings: Codable, Equatable {
    var enabled: Bool
    var allowlist: [String]
    var denylist: [String]
    var dedupeWindowSeconds: Int

    static let `default` = ClipboardMonitorSettings(
        enabled: true,
        allowlist: [],
        denylist: [],
        dedupeWindowSeconds: 20
    )
}

enum DownloadJobLifecycleState: String, Codable, CaseIterable {
    case queued
    case fetchingInfo
    case preparing
    case downloading
    case postprocessing
    case completed
    case failed
    case canceled
    case blocked
}

enum ToolID: String, Codable, CaseIterable, Hashable {
    case ytDlp = "yt-dlp"
    case ffmpeg = "ffmpeg"
    case aria2c = "aria2c"
}

struct ToolPolicy {
    static let requiredTools: [ToolID] = [.ytDlp, .ffmpeg]
    static let optionalTools: [ToolID] = [.aria2c]
    static let installableTools: [ToolID] = requiredTools + optionalTools
}

enum JobState: String, Codable {
    case idle
    case running
    case canceling
    case success
    case error
    case canceled
}

enum QueueItemState: String, Codable {
    case queued
    case running
    case canceling
    case success
    case failed
    case canceled
}

struct QueueItem: Identifiable, Equatable {
    let id: UUID
    var url: String
    var outputFolder: String
    var createdAt: Date
    var attemptCount: Int
    var state: QueueItemState
    var lastErrorMessage: String?

    init(
        id: UUID,
        url: String,
        outputFolder: String = "",
        createdAt: Date,
        attemptCount: Int,
        state: QueueItemState,
        lastErrorMessage: String?
    ) {
        self.id = id
        self.url = url
        self.outputFolder = outputFolder
        self.createdAt = createdAt
        self.attemptCount = attemptCount
        self.state = state
        self.lastErrorMessage = lastErrorMessage
    }
}

enum URLInputRowState: String {
    case valid
    case duplicate
    case invalid
    case blocked
}

struct URLInputRow: Identifiable, Equatable {
    let id: UUID
    let token: String
    let state: URLInputRowState
}

struct URLInputAnalysis: Equatable {
    var rows: [URLInputRow]
    var readyLinks: [String]
    var invalidLinks: [String]
    var duplicateLinks: [String]
    var blockedLinks: [String]

    static let empty = URLInputAnalysis(rows: [], readyLinks: [], invalidLinks: [], duplicateLinks: [], blockedLinks: [])
}

enum SmartPreset: String, CaseIterable, Identifiable {
    case fast
    case balanced
    case bestQuality
    case audioOnly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .fast:
            return "Fast"
        case .balanced:
            return "Balanced"
        case .bestQuality:
            return "Best quality"
        case .audioOnly:
            return "Audio only"
        }
    }
}

enum DownloadErrorCategory: String, Equatable {
    case auth
    case network
    case extractor
    case disk
    case postprocess
    case missingTool
    case unknown
}

struct DownloadJob: Codable, Identifiable {
    let id: UUID
    var createdAt: Date
    var urls: [String]

    var mediaType: MediaType
    var videoQuality: VideoQuality
    var compatibility: CompatibilityPreset
    var audioFormat: AudioFormat

    var playlistMode: PlaylistMode
    var playlistStart: Int?
    var playlistEnd: Int?

    var subtitleMode: SubtitleMode
    var subtitleLanguage: String?

    var authMode: AuthMode
    var browserName: String?
    var cookiesFilePath: String?
    var proxyType: ProxyType?
    var proxyAddress: String?
    var proxyPort: Int?
    var proxyUser: String?
    var proxyPassword: String?
    var redactedSecretsForPersistence: Bool?

    var outputFolder: String
    var outputTemplate: String
    var outputConflictPolicy: OutputConflictPolicy
    var outputRecipe: OutputRecipe
    var extraYtDlpArguments: String

    var rateLimit: String?
    var fragments: Int
    var concurrentDownloads: Int
    var aria2cConnections: Int

    var lifecycleState: DownloadJobLifecycleState
    var runInBackground: Bool
    var openFolderWhenDone: Bool
    var hidePersonalInformation: Bool

    init(id: UUID = UUID(), createdAt: Date = Date(), urls: [String]) {
        self.id = id
        self.createdAt = createdAt
        self.urls = urls

        self.mediaType = .videoWithAudio
        self.videoQuality = .best
        self.compatibility = .default
        self.audioFormat = .mp3

        self.playlistMode = .single
        self.playlistStart = nil
        self.playlistEnd = nil

        self.subtitleMode = .none
        self.subtitleLanguage = nil

        self.authMode = .none
        self.browserName = nil
        self.cookiesFilePath = nil
        self.proxyType = nil
        self.proxyAddress = nil
        self.proxyPort = nil
        self.proxyUser = nil
        self.proxyPassword = nil
        self.redactedSecretsForPersistence = nil

        self.outputFolder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.appendingPathComponent("Video Downloads").path
        self.outputTemplate = "%(title)s.%(ext)s"
        self.outputConflictPolicy = .skip
        self.outputRecipe = .defaultVideo
        self.extraYtDlpArguments = ""

        self.rateLimit = nil
        self.fragments = 16
        self.concurrentDownloads = 1
        self.aria2cConnections = 8

        self.lifecycleState = .queued
        self.runInBackground = false
        self.openFolderWhenDone = true
        self.hidePersonalInformation = false
    }
}

struct SettingsModel: Codable {
    var appMode: AppMode
    var jobStartPolicy: JobStartPolicy
    var safetyMode: SafetyMode
    var performanceProfile: PerformanceProfile
    var mediaType: MediaType
    var videoQuality: VideoQuality
    var compatibility: CompatibilityPreset
    var audioFormat: AudioFormat

    var playlistMode: PlaylistMode
    var playlistStart: Int?
    var playlistEnd: Int?

    var subtitleMode: SubtitleMode
    var subtitleLanguage: String?

    var authMode: AuthMode
    var browserName: String?
    var cookiesFilePath: String?

    var outputFolder: String
    var outputTemplate: String
    var outputConflictPolicy: OutputConflictPolicy
    var outputRecipe: OutputRecipe
    var extraYtDlpArguments: String

    var rateLimit: String?
    var fragments: Int
    var concurrentDownloads: Int
    var aria2cConnections: Int

    var runInBackground: Bool
    var openFolderWhenDone: Bool
    var pauseQueueAfterCurrent: Bool
    var newSettingsUI: Bool
    var showDebugSettings: Bool
    var startAtLogin: Bool
    var hidePersonalInformation: Bool
    var keyboardShortcutOpenMenu: String?
    var keyboardShortcutPasteTrimmed: String?
    var checkForUpdatesAutomatically: Bool
    var engineChannel: EngineChannel
    var engineUpdatePolicy: EngineUpdatePolicy
    var clipboardMonitor: ClipboardMonitorSettings
    var telemetryOptIn: Bool
    var proxyType: ProxyType
    var proxyAddress: String
    var proxyPort: Int
    var proxyUser: String
    var proxyPassword: String

    init(
        appMode: AppMode,
        jobStartPolicy: JobStartPolicy,
        safetyMode: SafetyMode,
        performanceProfile: PerformanceProfile,
        mediaType: MediaType,
        videoQuality: VideoQuality,
        compatibility: CompatibilityPreset,
        audioFormat: AudioFormat,
        playlistMode: PlaylistMode,
        playlistStart: Int?,
        playlistEnd: Int?,
        subtitleMode: SubtitleMode,
        subtitleLanguage: String?,
        authMode: AuthMode,
        browserName: String?,
        cookiesFilePath: String?,
        outputFolder: String,
        outputTemplate: String,
        outputConflictPolicy: OutputConflictPolicy,
        outputRecipe: OutputRecipe,
        extraYtDlpArguments: String,
        rateLimit: String?,
        fragments: Int,
        concurrentDownloads: Int,
        aria2cConnections: Int,
        runInBackground: Bool,
        openFolderWhenDone: Bool,
        pauseQueueAfterCurrent: Bool,
        newSettingsUI: Bool,
        showDebugSettings: Bool,
        startAtLogin: Bool,
        hidePersonalInformation: Bool,
        keyboardShortcutOpenMenu: String?,
        keyboardShortcutPasteTrimmed: String?,
        checkForUpdatesAutomatically: Bool,
        engineChannel: EngineChannel,
        engineUpdatePolicy: EngineUpdatePolicy,
        clipboardMonitor: ClipboardMonitorSettings,
        telemetryOptIn: Bool,
        proxyType: ProxyType,
        proxyAddress: String,
        proxyPort: Int,
        proxyUser: String,
        proxyPassword: String
    ) {
        self.appMode = appMode
        self.jobStartPolicy = jobStartPolicy
        self.safetyMode = safetyMode
        self.performanceProfile = performanceProfile
        self.mediaType = mediaType
        self.videoQuality = videoQuality
        self.compatibility = compatibility
        self.audioFormat = audioFormat
        self.playlistMode = playlistMode
        self.playlistStart = playlistStart
        self.playlistEnd = playlistEnd
        self.subtitleMode = subtitleMode
        self.subtitleLanguage = subtitleLanguage
        self.authMode = authMode
        self.browserName = browserName
        self.cookiesFilePath = cookiesFilePath
        self.outputFolder = outputFolder
        self.outputTemplate = outputTemplate
        self.outputConflictPolicy = outputConflictPolicy
        self.outputRecipe = outputRecipe
        self.extraYtDlpArguments = extraYtDlpArguments
        self.rateLimit = rateLimit
        self.fragments = fragments
        self.concurrentDownloads = concurrentDownloads
        self.aria2cConnections = aria2cConnections
        self.runInBackground = runInBackground
        self.openFolderWhenDone = openFolderWhenDone
        self.pauseQueueAfterCurrent = pauseQueueAfterCurrent
        self.newSettingsUI = newSettingsUI
        self.showDebugSettings = showDebugSettings
        self.startAtLogin = startAtLogin
        self.hidePersonalInformation = hidePersonalInformation
        self.keyboardShortcutOpenMenu = keyboardShortcutOpenMenu
        self.keyboardShortcutPasteTrimmed = keyboardShortcutPasteTrimmed
        self.checkForUpdatesAutomatically = checkForUpdatesAutomatically
        self.engineChannel = engineChannel
        self.engineUpdatePolicy = engineUpdatePolicy
        self.clipboardMonitor = clipboardMonitor
        self.telemetryOptIn = telemetryOptIn
        self.proxyType = proxyType
        self.proxyAddress = proxyAddress
        self.proxyPort = proxyPort
        self.proxyUser = proxyUser
        self.proxyPassword = proxyPassword
    }

    static func `default`() -> SettingsModel {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.appendingPathComponent("Video Downloads").path
        return SettingsModel(
            appMode: .casual,
            jobStartPolicy: .autoAfterValidation,
            safetyMode: .balanced,
            performanceProfile: .balanced,
            mediaType: .videoWithAudio,
            videoQuality: .best,
            compatibility: .default,
            audioFormat: .mp3,
            playlistMode: .single,
            playlistStart: nil,
            playlistEnd: nil,
            subtitleMode: .none,
            subtitleLanguage: "en",
            authMode: .none,
            browserName: "chrome",
            cookiesFilePath: nil,
            outputFolder: downloads,
            outputTemplate: "%(title)s.%(ext)s",
            outputConflictPolicy: .skip,
            outputRecipe: .defaultVideo,
            extraYtDlpArguments: "",
            rateLimit: nil,
            fragments: 16,
            concurrentDownloads: 1,
            aria2cConnections: 8,
            runInBackground: false,
            openFolderWhenDone: true,
            pauseQueueAfterCurrent: false,
            newSettingsUI: true,
            showDebugSettings: false,
            startAtLogin: false,
            hidePersonalInformation: false,
            keyboardShortcutOpenMenu: nil,
            keyboardShortcutPasteTrimmed: nil,
            checkForUpdatesAutomatically: true,
            engineChannel: .stable,
            engineUpdatePolicy: .autoCheckPromptApply,
            clipboardMonitor: .default,
            telemetryOptIn: false,
            proxyType: .none,
            proxyAddress: "",
            proxyPort: 0,
            proxyUser: "",
            proxyPassword: ""
        )
    }

    private enum CodingKeys: String, CodingKey {
        case appMode
        case jobStartPolicy
        case safetyMode
        case performanceProfile
        case mediaType
        case videoQuality
        case compatibility
        case audioFormat
        case playlistMode
        case playlistStart
        case playlistEnd
        case subtitleMode
        case subtitleLanguage
        case authMode
        case browserName
        case cookiesFilePath
        case outputFolder
        case outputTemplate
        case outputConflictPolicy
        case outputRecipe
        case extraYtDlpArguments
        case rateLimit
        case fragments
        case concurrentDownloads
        case aria2cConnections
        case runInBackground
        case openFolderWhenDone
        case pauseQueueAfterCurrent
        case newSettingsUI
        case showDebugSettings
        case startAtLogin
        case hidePersonalInformation
        case keyboardShortcutOpenMenu
        case keyboardShortcutPasteTrimmed
        case checkForUpdatesAutomatically
        case engineChannel
        case engineUpdatePolicy
        case clipboardMonitor
        case telemetryOptIn
        case proxyType
        case proxyAddress
        case proxyPort
        case proxyUser
        case proxyPassword
    }

    init(from decoder: Decoder) throws {
        let defaults = Self.default()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appMode = try container.decodeIfPresent(AppMode.self, forKey: .appMode) ?? defaults.appMode
        jobStartPolicy = try container.decodeIfPresent(JobStartPolicy.self, forKey: .jobStartPolicy) ?? defaults.jobStartPolicy
        safetyMode = try container.decodeIfPresent(SafetyMode.self, forKey: .safetyMode) ?? defaults.safetyMode
        performanceProfile = try container.decodeIfPresent(PerformanceProfile.self, forKey: .performanceProfile) ?? defaults.performanceProfile
        mediaType = try container.decodeIfPresent(MediaType.self, forKey: .mediaType) ?? defaults.mediaType
        videoQuality = try container.decodeIfPresent(VideoQuality.self, forKey: .videoQuality) ?? defaults.videoQuality
        compatibility = try container.decodeIfPresent(CompatibilityPreset.self, forKey: .compatibility) ?? defaults.compatibility
        audioFormat = try container.decodeIfPresent(AudioFormat.self, forKey: .audioFormat) ?? defaults.audioFormat
        playlistMode = try container.decodeIfPresent(PlaylistMode.self, forKey: .playlistMode) ?? defaults.playlistMode
        playlistStart = try container.decodeIfPresent(Int.self, forKey: .playlistStart)
        playlistEnd = try container.decodeIfPresent(Int.self, forKey: .playlistEnd)
        subtitleMode = try container.decodeIfPresent(SubtitleMode.self, forKey: .subtitleMode) ?? defaults.subtitleMode
        subtitleLanguage = try container.decodeIfPresent(String.self, forKey: .subtitleLanguage) ?? defaults.subtitleLanguage
        authMode = try container.decodeIfPresent(AuthMode.self, forKey: .authMode) ?? defaults.authMode
        browserName = try container.decodeIfPresent(String.self, forKey: .browserName) ?? defaults.browserName
        cookiesFilePath = try container.decodeIfPresent(String.self, forKey: .cookiesFilePath)
        outputFolder = try container.decodeIfPresent(String.self, forKey: .outputFolder) ?? defaults.outputFolder
        outputTemplate = try container.decodeIfPresent(String.self, forKey: .outputTemplate) ?? defaults.outputTemplate
        outputConflictPolicy = try container.decodeIfPresent(OutputConflictPolicy.self, forKey: .outputConflictPolicy) ?? defaults.outputConflictPolicy
        outputRecipe = try container.decodeIfPresent(OutputRecipe.self, forKey: .outputRecipe) ?? defaults.outputRecipe
        extraYtDlpArguments = try container.decodeIfPresent(String.self, forKey: .extraYtDlpArguments) ?? defaults.extraYtDlpArguments
        rateLimit = try container.decodeIfPresent(String.self, forKey: .rateLimit)
        fragments = try container.decodeIfPresent(Int.self, forKey: .fragments) ?? defaults.fragments
        concurrentDownloads = try container.decodeIfPresent(Int.self, forKey: .concurrentDownloads) ?? defaults.concurrentDownloads
        aria2cConnections = try container.decodeIfPresent(Int.self, forKey: .aria2cConnections) ?? defaults.aria2cConnections
        runInBackground = try container.decodeIfPresent(Bool.self, forKey: .runInBackground) ?? defaults.runInBackground
        openFolderWhenDone = try container.decodeIfPresent(Bool.self, forKey: .openFolderWhenDone) ?? defaults.openFolderWhenDone
        pauseQueueAfterCurrent = try container.decodeIfPresent(Bool.self, forKey: .pauseQueueAfterCurrent) ?? defaults.pauseQueueAfterCurrent
        newSettingsUI = try container.decodeIfPresent(Bool.self, forKey: .newSettingsUI) ?? defaults.newSettingsUI
        showDebugSettings = try container.decodeIfPresent(Bool.self, forKey: .showDebugSettings) ?? defaults.showDebugSettings
        startAtLogin = try container.decodeIfPresent(Bool.self, forKey: .startAtLogin) ?? defaults.startAtLogin
        hidePersonalInformation = try container.decodeIfPresent(Bool.self, forKey: .hidePersonalInformation) ?? defaults.hidePersonalInformation
        keyboardShortcutOpenMenu = try container.decodeIfPresent(String.self, forKey: .keyboardShortcutOpenMenu)
        keyboardShortcutPasteTrimmed = try container.decodeIfPresent(String.self, forKey: .keyboardShortcutPasteTrimmed)
        checkForUpdatesAutomatically = try container.decodeIfPresent(Bool.self, forKey: .checkForUpdatesAutomatically) ?? defaults.checkForUpdatesAutomatically
        engineChannel = try container.decodeIfPresent(EngineChannel.self, forKey: .engineChannel) ?? defaults.engineChannel
        engineUpdatePolicy = try container.decodeIfPresent(EngineUpdatePolicy.self, forKey: .engineUpdatePolicy) ?? defaults.engineUpdatePolicy
        clipboardMonitor = try container.decodeIfPresent(ClipboardMonitorSettings.self, forKey: .clipboardMonitor) ?? defaults.clipboardMonitor
        telemetryOptIn = try container.decodeIfPresent(Bool.self, forKey: .telemetryOptIn) ?? defaults.telemetryOptIn
        proxyType = try container.decodeIfPresent(ProxyType.self, forKey: .proxyType) ?? defaults.proxyType
        proxyAddress = try container.decodeIfPresent(String.self, forKey: .proxyAddress) ?? defaults.proxyAddress
        proxyPort = try container.decodeIfPresent(Int.self, forKey: .proxyPort) ?? defaults.proxyPort
        proxyUser = try container.decodeIfPresent(String.self, forKey: .proxyUser) ?? defaults.proxyUser
        proxyPassword = try container.decodeIfPresent(String.self, forKey: .proxyPassword) ?? defaults.proxyPassword
    }
}
