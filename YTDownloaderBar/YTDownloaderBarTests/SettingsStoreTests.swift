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
        XCTAssertEqual(store2.model.connectionsCount, 12)
        XCTAssertFalse(store2.model.embedMetadata)
        XCTAssertFalse(store2.model.embedThumbnail)
        XCTAssertTrue(store2.model.embedSubtitles)
        XCTAssertEqual(store2.model.chaptersMode, .embed)
        XCTAssertTrue(store2.model.liveFromStart)
        XCTAssertEqual(store2.model.waitForVideoSeconds, 25)
    }
}
