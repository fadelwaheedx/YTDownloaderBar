import XCTest
@testable import YT_Downloader

final class PanelVisibilityTests: XCTestCase {
    func testSimpleModeHidesAdvancedPanels() {
        let input = PanelVisibilityInput(
            mode: .casual,
            capabilities: .unknown,
            showAdvanced: true,
            showAuthAdvanced: true,
            forcePlaylistUI: false,
            hasAria2c: true
        )

        let visibility = PanelVisibility(input: input)
        XCTAssertFalse(visibility.showAdvancedDrawer)
        XCTAssertFalse(visibility.showFormatPanel)
        XCTAssertFalse(visibility.showSubtitlesPanel)
        XCTAssertFalse(visibility.showNetworkPanel)
    }

    func testProModeShowsCapabilityDrivenPanels() {
        let cap = SiteCapabilitySnapshot(
            siteName: "YouTube",
            extractorKey: "Youtube",
            domain: "youtube.com",
            isPlaylistDetected: true,
            playlistCount: 88,
            isLive: false,
            hasFormats: true,
            hasSeparateAV: true,
            hasSubtitles: true,
            hasAutoCaptions: true,
            hasChapters: true,
            hasThumbnails: true,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .high
        )
        let input = PanelVisibilityInput(
            mode: .pro,
            capabilities: cap,
            showAdvanced: true,
            showAuthAdvanced: false,
            forcePlaylistUI: false,
            hasAria2c: true
        )

        let visibility = PanelVisibility(input: input)
        XCTAssertTrue(visibility.showAdvancedDrawer)
        XCTAssertTrue(visibility.showPlaylistPanel)
        XCTAssertTrue(visibility.showFormatPanel)
        XCTAssertTrue(visibility.showSubtitlesPanel)
        XCTAssertTrue(visibility.showChaptersPanel)
        XCTAssertTrue(visibility.showNetworkPanel)
        XCTAssertTrue(visibility.showAria2Toggle)
    }
}
