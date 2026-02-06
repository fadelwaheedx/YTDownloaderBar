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
}
