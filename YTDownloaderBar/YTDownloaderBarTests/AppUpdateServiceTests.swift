import XCTest
@testable import YT_Downloader

@MainActor
final class AppUpdateServiceTests: XCTestCase {
    private var validPublicKey: String {
        Data(repeating: 0x42, count: 32).base64EncodedString()
    }

    private func makeBundle(info: [String: Any]) throws -> Bundle {
        let bundleURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SparkleConfig-\(UUID().uuidString)")
            .appendingPathExtension("bundle")
        try FileManager.default.createDirectory(at: bundleURL, withIntermediateDirectories: true)

        var plist = info
        plist["CFBundleIdentifier"] = "com.example.tests.\(UUID().uuidString)"
        plist["CFBundleName"] = "SparkleConfigTests"
        plist["CFBundleVersion"] = "1"
        plist["CFBundleShortVersionString"] = "1.0"
        plist["CFBundlePackageType"] = "BNDL"

        let infoURL = bundleURL.appendingPathComponent("Info.plist")
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: infoURL)

        guard let bundle = Bundle(url: bundleURL) else {
            throw NSError(domain: "AppUpdateServiceTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create bundle"])
        }
        return bundle
    }

    func testHTTPFeedURLIsRejected() throws {
        let bundle = try makeBundle(
            info: [
                "SUFeedURL": "http://example.com/appcast.xml",
                "SUPublicEDKey": validPublicKey
            ]
        )

        let service = AppUpdateService(startingUpdater: false, bundle: bundle)
        XCTAssertFalse(service.canCheckForUpdates)
        XCTAssertTrue(service.availabilityDescription.contains("Unavailable"))
    }

    func testHTTPSFeedURLWithValidKeyEnablesChecks() throws {
        let bundle = try makeBundle(
            info: [
                "SUFeedURL": "https://example.com/appcast.xml",
                "SUPublicEDKey": validPublicKey
            ]
        )

        let service = AppUpdateService(startingUpdater: false, bundle: bundle)
        XCTAssertTrue(service.canCheckForUpdates)
        XCTAssertTrue(service.availabilityDescription.contains("Ready"))
    }

    func testCheckForUpdatesIsNoOpWhenUnavailable() throws {
        let bundle = try makeBundle(
            info: [
                "SUFeedURL": "http://example.com/appcast.xml",
                "SUPublicEDKey": validPublicKey
            ]
        )
        let service = AppUpdateService(startingUpdater: false, bundle: bundle)
        XCTAssertFalse(service.canCheckForUpdates)

        service.checkForUpdates()

        XCTAssertTrue(service.availabilityDescription.contains("Unavailable"))
    }
}
