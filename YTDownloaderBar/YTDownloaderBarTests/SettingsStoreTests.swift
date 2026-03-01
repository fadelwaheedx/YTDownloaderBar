import XCTest
@testable import YT_Downloader

final class SettingsStoreTests: XCTestCase {
    func testPersistSettings() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests")
        let store = SettingsStore(defaults: defaults)
        store.model.outputTemplate = "%(title)s.%(ext)s"
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.outputTemplate, "%(title)s.%(ext)s")
    }

    func testOnboardingPersistence() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.Onboarding")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.Onboarding")

        let store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.didCompleteOnboarding)

        store.didCompleteOnboarding = true
        let store2 = SettingsStore(defaults: defaults)
        XCTAssertTrue(store2.didCompleteOnboarding)
    }

    func testOnboardingResetPersistence() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.OnboardingReset")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.OnboardingReset")

        let store = SettingsStore(defaults: defaults)
        store.didCompleteOnboarding = true
        store.didCompleteOnboarding = false

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertFalse(store2.didCompleteOnboarding)
    }

    func testRunOptionTogglesPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.RunOptions")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.RunOptions")

        let store = SettingsStore(defaults: defaults)
        store.model.runInBackground = true
        store.model.openFolderWhenDone = false
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertTrue(store2.model.runInBackground)
        XCTAssertFalse(store2.model.openFolderWhenDone)
    }

    func testProxyPasswordIsNotPersistedInUserDefaults() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ProxySecret")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ProxySecret")

        let store = SettingsStore(defaults: defaults)
        store.model.proxyPassword = "super-secret-value"
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.proxyPassword, "")
    }

    func testProxySettingsPersistWithoutPassword() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ProxySettings")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ProxySettings")

        let store = SettingsStore(defaults: defaults)
        store.model.proxyType = .socks5
        store.model.proxyAddress = "127.0.0.1"
        store.model.proxyPort = 1080
        store.model.proxyUser = "alice"
        store.model.proxyPassword = "super-secret"
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.proxyType, .socks5)
        XCTAssertEqual(store2.model.proxyAddress, "127.0.0.1")
        XCTAssertEqual(store2.model.proxyPort, 1080)
        XCTAssertEqual(store2.model.proxyUser, "alice")
        XCTAssertEqual(store2.model.proxyPassword, "")
    }

    func testAuthSettingsPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.AuthSettings")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.AuthSettings")

        let store = SettingsStore(defaults: defaults)
        store.model.authMode = .cookiesFile
        store.model.browserName = "safari"
        store.model.cookiesFilePath = "/tmp/cookies.txt"
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.authMode, .cookiesFile)
        XCTAssertEqual(store2.model.browserName, "safari")
        XCTAssertEqual(store2.model.cookiesFilePath, "/tmp/cookies.txt")
    }

    func testShortcutPreferencesPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.Shortcuts")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.Shortcuts")

        let store = SettingsStore(defaults: defaults)
        store.model.keyboardShortcutOpenMenu = "⌥⌘Y"
        store.model.keyboardShortcutPasteTrimmed = "⌥⌘T"
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.keyboardShortcutOpenMenu, "⌥⌘Y")
        XCTAssertEqual(store2.model.keyboardShortcutPasteTrimmed, "⌥⌘T")
    }

    func testShortcutPreferencesClearPersistsDisabledState() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ShortcutsCleared")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ShortcutsCleared")

        let store = SettingsStore(defaults: defaults)
        store.model.keyboardShortcutOpenMenu = "⌥⌘Y"
        store.model.keyboardShortcutPasteTrimmed = "⌥⌘T"
        store.save()

        store.model.keyboardShortcutOpenMenu = nil
        store.model.keyboardShortcutPasteTrimmed = nil
        store.save()

        let reopened = SettingsStore(defaults: defaults)
        XCTAssertNil(reopened.model.keyboardShortcutOpenMenu)
        XCTAssertNil(reopened.model.keyboardShortcutPasteTrimmed)
    }

    func testOutputConflictPolicyPersists() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.OutputConflict")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.OutputConflict")

        let store = SettingsStore(defaults: defaults)
        store.model.outputConflictPolicy = .autoRename
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.outputConflictPolicy, .autoRename)
    }

    func testExtraYTDlpArgumentsPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ExtraArgs")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ExtraArgs")

        let store = SettingsStore(defaults: defaults)
        store.model.extraYtDlpArguments = "--geo-bypass --download-sections \"*00:10-00:30\""
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.extraYtDlpArguments, "--geo-bypass --download-sections \"*00:10-00:30\"")
    }

    func testClassicManagerOptionsPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ClassicManager")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ClassicManager")

        let store = SettingsStore(defaults: defaults)
        store.model.bandwidthLimitKBps = 512
        store.model.rememberOnResume = true
        store.model.showCompletionDialog = false
        store.model.connectionsCount = 12
        store.model.fragments = 99
        store.model.aria2cConnections = 99
        store.model.concurrentDownloads = 99
        store.model.embedMetadata = false
        store.model.embedThumbnail = false
        store.model.embedSubtitles = true
        store.model.chaptersMode = .embed
        store.model.liveFromStart = true
        store.model.waitForVideoSeconds = 25
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertEqual(store2.model.bandwidthLimitKBps, 512)
        XCTAssertTrue(store2.model.rememberOnResume)
        XCTAssertFalse(store2.model.showCompletionDialog)
        XCTAssertEqual(store2.model.connectionsCount, 8)
        XCTAssertEqual(store2.model.fragments, 8)
        XCTAssertEqual(store2.model.aria2cConnections, 8)
        XCTAssertEqual(store2.model.concurrentDownloads, 2)
        XCTAssertFalse(store2.model.embedMetadata)
        XCTAssertFalse(store2.model.embedThumbnail)
        XCTAssertTrue(store2.model.embedSubtitles)
        XCTAssertEqual(store2.model.chaptersMode, .embed)
        XCTAssertTrue(store2.model.liveFromStart)
        XCTAssertEqual(store2.model.waitForVideoSeconds, 25)
    }

    func testGeneralPreferencesPersist() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.GeneralPrefs")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.GeneralPrefs")

        let store = SettingsStore(defaults: defaults)
        store.model.startAtLogin = true
        store.model.hidePersonalInformation = true
        store.model.telemetryOptIn = true
        store.model.jobStartPolicy = .manual
        store.model.clipboardMonitor = ClipboardMonitorSettings(
            enabled: false,
            allowlist: ["youtube.com"],
            denylist: ["adult.example"],
            dedupeWindowSeconds: 45
        )
        store.save()

        let store2 = SettingsStore(defaults: defaults)
        XCTAssertTrue(store2.model.startAtLogin)
        XCTAssertTrue(store2.model.hidePersonalInformation)
        XCTAssertTrue(store2.model.telemetryOptIn)
        XCTAssertEqual(store2.model.jobStartPolicy, .manual)
        XCTAssertEqual(
            store2.model.clipboardMonitor,
            ClipboardMonitorSettings(
                enabled: false,
                allowlist: ["youtube.com"],
                denylist: ["adult.example"],
                dedupeWindowSeconds: 45
            )
        )
    }

    func testClipboardMonitoringPreferencePersistsAcrossLaunches() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.ClipboardPersist")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.ClipboardPersist")

        let store = SettingsStore(defaults: defaults)
        var monitor = store.model.clipboardMonitor
        monitor.enabled = false
        monitor.allowlist = ["example.com"]
        monitor.denylist = ["blocked.example"]
        monitor.dedupeWindowSeconds = 90
        store.model.clipboardMonitor = monitor
        store.save()

        let reopenedStore = SettingsStore(defaults: defaults)
        XCTAssertEqual(
            reopenedStore.model.clipboardMonitor,
            ClipboardMonitorSettings(
                enabled: false,
                allowlist: ["example.com"],
                denylist: ["blocked.example"],
                dedupeWindowSeconds: 90
            )
        )
    }

    func testCustomHeadersPersistWithSensitiveValuesRedacted() {
        let defaults = UserDefaults(suiteName: "SettingsStoreTests.HeadersRedaction")!
        defaults.removePersistentDomain(forName: "SettingsStoreTests.HeadersRedaction")

        let store = SettingsStore(defaults: defaults)
        store.model.customHTTPHeaders = """
Authorization: Bearer top-secret
Cookie: SESSIONID=abc
X-Trace: 123
"""
        store.save()

        let reopened = SettingsStore(defaults: defaults)
        let persisted = reopened.model.customHTTPHeaders ?? ""
        XCTAssertTrue(persisted.contains("Authorization: <redacted>"))
        XCTAssertTrue(persisted.contains("Cookie: <redacted>"))
        XCTAssertTrue(persisted.contains("X-Trace: 123"))
    }
}
