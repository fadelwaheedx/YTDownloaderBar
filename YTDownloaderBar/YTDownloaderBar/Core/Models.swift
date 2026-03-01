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

enum ChaptersMode: String, Codable, CaseIterable {
    case none
    case embed
    case split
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

enum NetworkHeaderPolicy: String, Codable, CaseIterable {
    case safeDefault
    case allowAuthorization
    case unrestricted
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

struct SafetyPolicySettings: Codable, Equatable {
    var allowlistDomains: [String]
    var denylistDomains: [String]
    var denyExtractorKeys: [String]
    var keywordFilters: [String]
    var blockGenericExtractorUnlessAllowlisted: Bool

    static let `default` = SafetyPolicySettings(
        allowlistDomains: [],
        denylistDomains: [],
        denyExtractorKeys: [],
        keywordFilters: [],
        blockGenericExtractorUnlessAllowlisted: true
    )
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
    var title: String? = nil
    var descriptionText: String? = nil
    var tags: [String] = []
    var ageLimit: Int? = nil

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
        confidence: .unknown,
        title: nil,
        descriptionText: nil,
        tags: [],
        ageLimit: nil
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
    case paused
    case canceling
    case success
    case error
    case canceled
}

enum QueueItemState: String, Codable {
    case queued
    case running
    case paused
    case canceling
    case success
    case failed
    case canceled
}

struct DownloadJobProgressSnapshot: Codable, Equatable {
    var percent: Double
    var downloadedBytes: Int64
    var totalBytes: Int64
    var speedBps: Int64
    var etaSec: Int?
    var updatedAt: Date
}

struct DownloadJobRunSnapshot: Codable, Equatable {
    var startedAt: Date?
    var endedAt: Date?
    var exitCode: Int32?
    var wasUserPaused: Bool
}

struct DownloadJobPersistenceRecord: Codable, Identifiable, Equatable {
    var id: UUID
    var createdAt: Date
    var url: String
    var title: String?
    var extractorKey: String?
    var domain: String?
    var status: String
    var lastError: String?
    var playlistMode: PlaylistMode
    var rangeFrom: Int?
    var rangeTo: Int?
    var outputFolder: String
    var outputTemplate: String
    var finalFilePath: String?
    var commandSummary: String?
    var expectedFileName: String?
    var overwritePolicy: OutputConflictPolicy
    var safeFilenames: Bool
    var resumeEnabled: Bool
    var presetName: String
    var formatSelector: String?
    var formatSort: String?
    var customHTTPHeaders: String?
    var networkHeaderPolicy: NetworkHeaderPolicy?
    var embedMetadata: Bool
    var embedThumbnail: Bool
    var subtitlesMode: SubtitleMode
    var subtitleLanguages: String?
    var embedSubtitles: Bool
    var convertSubtitlesTo: String?
    var chaptersMode: String
    var bandwidthLimitKBps: Int
    var connectionsCount: Int
    var rememberOnResume: Bool
    var proxy: String?
    var cookiesFromBrowser: String?
    var cookiesFilePath: String?
    var workingDirectory: String
    var partialPaths: [String]
    var lastProgress: DownloadJobProgressSnapshot?
    var lastRun: DownloadJobRunSnapshot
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

enum SmartPreset: String, Codable, CaseIterable, Identifiable {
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
    var embedSubtitles: Bool
    var chaptersMode: ChaptersMode
    var liveFromStart: Bool
    var waitForVideoSeconds: Int?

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
    var customFormatSelector: String?
    var customFormatSort: String?
    var customHTTPHeaders: String?
    var networkHeaderPolicy: NetworkHeaderPolicy
    var embedMetadata: Bool
    var embedThumbnail: Bool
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
        self.embedSubtitles = false
        self.chaptersMode = .none
        self.liveFromStart = false
        self.waitForVideoSeconds = nil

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
        self.customFormatSelector = nil
        self.customFormatSort = nil
        self.customHTTPHeaders = nil
        self.networkHeaderPolicy = .safeDefault
        self.embedMetadata = true
        self.embedThumbnail = true
        self.extraYtDlpArguments = ""

        self.rateLimit = nil
        self.fragments = 4
        self.concurrentDownloads = 2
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
    var safetyPolicy: SafetyPolicySettings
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
    var embedSubtitles: Bool
    var chaptersMode: ChaptersMode
    var liveFromStart: Bool
    var waitForVideoSeconds: Int?

    var authMode: AuthMode
    var browserName: String?
    var cookiesFilePath: String?

    var outputFolder: String
    var outputTemplate: String
    var outputConflictPolicy: OutputConflictPolicy
    var outputRecipe: OutputRecipe
    var customFormatSelector: String?
    var customFormatSort: String?
    var customHTTPHeaders: String?
    var networkHeaderPolicy: NetworkHeaderPolicy
    var embedMetadata: Bool
    var embedThumbnail: Bool
    var extraYtDlpArguments: String

    var rateLimit: String?
    var fragments: Int
    var concurrentDownloads: Int
    var aria2cConnections: Int
    var bandwidthLimitKBps: Int
    var rememberOnResume: Bool
    var showCompletionDialog: Bool
    var connectionsCount: Int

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
    var activeExperiments: [String: String]
    var proxyType: ProxyType
    var proxyAddress: String
    var proxyPort: Int
    var proxyUser: String
    var proxyPassword: String

    init(
        appMode: AppMode,
        jobStartPolicy: JobStartPolicy,
        safetyMode: SafetyMode,
        safetyPolicy: SafetyPolicySettings,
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
        embedSubtitles: Bool,
        chaptersMode: ChaptersMode,
        liveFromStart: Bool,
        waitForVideoSeconds: Int?,
        authMode: AuthMode,
        browserName: String?,
        cookiesFilePath: String?,
        outputFolder: String,
        outputTemplate: String,
        outputConflictPolicy: OutputConflictPolicy,
        outputRecipe: OutputRecipe,
        customFormatSelector: String?,
        customFormatSort: String?,
        customHTTPHeaders: String?,
        networkHeaderPolicy: NetworkHeaderPolicy,
        embedMetadata: Bool,
        embedThumbnail: Bool,
        extraYtDlpArguments: String,
        rateLimit: String?,
        fragments: Int,
        concurrentDownloads: Int,
        aria2cConnections: Int,
        bandwidthLimitKBps: Int,
        rememberOnResume: Bool,
        showCompletionDialog: Bool,
        connectionsCount: Int,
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
        activeExperiments: [String: String],
        proxyType: ProxyType,
        proxyAddress: String,
        proxyPort: Int,
        proxyUser: String,
        proxyPassword: String
    ) {
        self.appMode = appMode
        self.jobStartPolicy = jobStartPolicy
        self.safetyMode = safetyMode
        self.safetyPolicy = safetyPolicy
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
        self.embedSubtitles = embedSubtitles
        self.chaptersMode = chaptersMode
        self.liveFromStart = liveFromStart
        self.waitForVideoSeconds = waitForVideoSeconds
        self.authMode = authMode
        self.browserName = browserName
        self.cookiesFilePath = cookiesFilePath
        self.outputFolder = outputFolder
        self.outputTemplate = outputTemplate
        self.outputConflictPolicy = outputConflictPolicy
        self.outputRecipe = outputRecipe
        self.customFormatSelector = customFormatSelector
        self.customFormatSort = customFormatSort
        self.customHTTPHeaders = customHTTPHeaders
        self.networkHeaderPolicy = networkHeaderPolicy
        self.embedMetadata = embedMetadata
        self.embedThumbnail = embedThumbnail
        self.extraYtDlpArguments = extraYtDlpArguments
        self.rateLimit = rateLimit
        self.fragments = fragments
        self.concurrentDownloads = concurrentDownloads
        self.aria2cConnections = aria2cConnections
        self.bandwidthLimitKBps = bandwidthLimitKBps
        self.rememberOnResume = rememberOnResume
        self.showCompletionDialog = showCompletionDialog
        self.connectionsCount = connectionsCount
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
        self.activeExperiments = activeExperiments
        self.proxyType = proxyType
        self.proxyAddress = proxyAddress
        self.proxyPort = proxyPort
        self.proxyUser = proxyUser
        self.proxyPassword = proxyPassword
    }

    static func `default`() -> SettingsModel {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first!.appendingPathComponent("Video Downloads").path
        
        #if DEBUG
        let defaultShowDebug = true
        #else
        let defaultShowDebug = false
        #endif
        
        return SettingsModel(
            appMode: .casual,
            jobStartPolicy: .autoAfterValidation,
            safetyMode: .balanced,
            safetyPolicy: .default,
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
            embedSubtitles: false,
            chaptersMode: .none,
            liveFromStart: false,
            waitForVideoSeconds: nil,
            authMode: .none,
            browserName: "chrome",
            cookiesFilePath: nil,
            outputFolder: downloads,
            outputTemplate: "%(title)s.%(ext)s",
            outputConflictPolicy: .skip,
            outputRecipe: .defaultVideo,
            customFormatSelector: nil,
            customFormatSort: nil,
            customHTTPHeaders: nil,
            networkHeaderPolicy: .safeDefault,
            embedMetadata: true,
            embedThumbnail: true,
            extraYtDlpArguments: "",
            rateLimit: nil,
            fragments: 4,
            concurrentDownloads: 2,
            aria2cConnections: 8,
            bandwidthLimitKBps: 0,
            rememberOnResume: false,
            showCompletionDialog: true,
            connectionsCount: 8,
            runInBackground: false,
            openFolderWhenDone: true,
            pauseQueueAfterCurrent: false,
            newSettingsUI: true,
            showDebugSettings: defaultShowDebug,
            startAtLogin: false,
            hidePersonalInformation: false,
            keyboardShortcutOpenMenu: nil,
            keyboardShortcutPasteTrimmed: nil,
            checkForUpdatesAutomatically: true,
            engineChannel: .stable,
            engineUpdatePolicy: .autoCheckPromptApply,
            clipboardMonitor: .default,
            telemetryOptIn: false,
            activeExperiments: [:],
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
        case safetyPolicy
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
        case embedSubtitles
        case chaptersMode
        case liveFromStart
        case waitForVideoSeconds
        case authMode
        case browserName
        case cookiesFilePath
        case outputFolder
        case outputTemplate
        case outputConflictPolicy
        case outputRecipe
        case customFormatSelector
        case customFormatSort
        case customHTTPHeaders
        case networkHeaderPolicy
        case embedMetadata
        case embedThumbnail
        case extraYtDlpArguments
        case rateLimit
        case fragments
        case concurrentDownloads
        case aria2cConnections
        case bandwidthLimitKBps
        case rememberOnResume
        case showCompletionDialog
        case connectionsCount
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
        case activeExperiments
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
        safetyPolicy = try container.decodeIfPresent(SafetyPolicySettings.self, forKey: .safetyPolicy) ?? defaults.safetyPolicy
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
        embedSubtitles = try container.decodeIfPresent(Bool.self, forKey: .embedSubtitles) ?? defaults.embedSubtitles
        chaptersMode = try container.decodeIfPresent(ChaptersMode.self, forKey: .chaptersMode) ?? defaults.chaptersMode
        liveFromStart = try container.decodeIfPresent(Bool.self, forKey: .liveFromStart) ?? defaults.liveFromStart
        waitForVideoSeconds = try container.decodeIfPresent(Int.self, forKey: .waitForVideoSeconds) ?? defaults.waitForVideoSeconds
        authMode = try container.decodeIfPresent(AuthMode.self, forKey: .authMode) ?? defaults.authMode
        browserName = try container.decodeIfPresent(String.self, forKey: .browserName) ?? defaults.browserName
        cookiesFilePath = try container.decodeIfPresent(String.self, forKey: .cookiesFilePath)
        outputFolder = try container.decodeIfPresent(String.self, forKey: .outputFolder) ?? defaults.outputFolder
        outputTemplate = try container.decodeIfPresent(String.self, forKey: .outputTemplate) ?? defaults.outputTemplate
        outputConflictPolicy = try container.decodeIfPresent(OutputConflictPolicy.self, forKey: .outputConflictPolicy) ?? defaults.outputConflictPolicy
        outputRecipe = try container.decodeIfPresent(OutputRecipe.self, forKey: .outputRecipe) ?? defaults.outputRecipe
        customFormatSelector = try container.decodeIfPresent(String.self, forKey: .customFormatSelector)
        customFormatSort = try container.decodeIfPresent(String.self, forKey: .customFormatSort)
        customHTTPHeaders = try container.decodeIfPresent(String.self, forKey: .customHTTPHeaders)
        networkHeaderPolicy = try container.decodeIfPresent(NetworkHeaderPolicy.self, forKey: .networkHeaderPolicy) ?? defaults.networkHeaderPolicy
        embedMetadata = try container.decodeIfPresent(Bool.self, forKey: .embedMetadata) ?? defaults.embedMetadata
        embedThumbnail = try container.decodeIfPresent(Bool.self, forKey: .embedThumbnail) ?? defaults.embedThumbnail
        extraYtDlpArguments = try container.decodeIfPresent(String.self, forKey: .extraYtDlpArguments) ?? defaults.extraYtDlpArguments
        rateLimit = try container.decodeIfPresent(String.self, forKey: .rateLimit)
        let decodedFragments = try container.decodeIfPresent(Int.self, forKey: .fragments) ?? defaults.fragments
        fragments = max(1, min(8, decodedFragments))
        let decodedConcurrentDownloads = try container.decodeIfPresent(Int.self, forKey: .concurrentDownloads) ?? defaults.concurrentDownloads
        concurrentDownloads = max(1, min(4, decodedConcurrentDownloads))
        let decodedAria2cConnections = try container.decodeIfPresent(Int.self, forKey: .aria2cConnections) ?? defaults.aria2cConnections
        aria2cConnections = max(1, min(8, decodedAria2cConnections))
        bandwidthLimitKBps = try container.decodeIfPresent(Int.self, forKey: .bandwidthLimitKBps) ?? defaults.bandwidthLimitKBps
        rememberOnResume = try container.decodeIfPresent(Bool.self, forKey: .rememberOnResume) ?? defaults.rememberOnResume
        showCompletionDialog = try container.decodeIfPresent(Bool.self, forKey: .showCompletionDialog) ?? defaults.showCompletionDialog
        let decodedConnectionsCount = try container.decodeIfPresent(Int.self, forKey: .connectionsCount) ?? defaults.connectionsCount
        connectionsCount = max(1, min(8, decodedConnectionsCount))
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
        activeExperiments = try container.decodeIfPresent([String: String].self, forKey: .activeExperiments) ?? defaults.activeExperiments
        proxyType = try container.decodeIfPresent(ProxyType.self, forKey: .proxyType) ?? defaults.proxyType
        proxyAddress = try container.decodeIfPresent(String.self, forKey: .proxyAddress) ?? defaults.proxyAddress
        proxyPort = try container.decodeIfPresent(Int.self, forKey: .proxyPort) ?? defaults.proxyPort
        proxyUser = try container.decodeIfPresent(String.self, forKey: .proxyUser) ?? defaults.proxyUser
        proxyPassword = try container.decodeIfPresent(String.self, forKey: .proxyPassword) ?? defaults.proxyPassword
    }
}
