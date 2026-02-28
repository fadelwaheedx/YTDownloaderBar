import XCTest
@testable import YT_Downloader

final class SiteProfileStoreTests: XCTestCase {
    private func makeStore() -> SiteProfileStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("site-profile-store-\(UUID().uuidString).json")
        return SiteProfileStore(fileURL: url)
    }

    func testUpsertLoadAndRemoveProfile() {
        let store = makeStore()
        let profile = SiteProfile(
            domain: "YouTube.COM",
            defaultPreset: .bestQuality,
            defaultPlaylistMode: .full,
            defaultSubtitleLanguage: "en",
            preferredFormatSelector: "137+140",
            preferredFormatSort: "res,br",
            updatedAt: Date(timeIntervalSince1970: 0)
        )

        XCTAssertTrue(store.upsert(profile))

        let loaded = store.profile(forDomain: "youtube.com")
        XCTAssertEqual(loaded?.domain, "youtube.com")
        XCTAssertEqual(loaded?.defaultPreset, .bestQuality)
        XCTAssertEqual(loaded?.defaultPlaylistMode, .full)
        XCTAssertEqual(loaded?.preferredFormatSelector, "137+140")

        XCTAssertTrue(store.remove(domain: "YOUTUBE.COM"))
        XCTAssertNil(store.profile(forDomain: "youtube.com"))
    }
}
