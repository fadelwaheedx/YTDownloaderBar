import XCTest
@testable import YT_Downloader

final class SafetyPolicyBundleServiceTests: XCTestCase {
    func testEncodeDecodeNormalizesRules() throws {
        let service = SafetyPolicyBundleService()
        let bundle = SafetyPolicyBundle.makeDefault(
            bundleIdentifier: "com.test.app",
            safetyMode: .strictAllowlistOnly,
            policy: SafetyPolicySettings(
                allowlistDomains: [" YouTube.com ", "youtube.com"],
                denylistDomains: ["example.com"],
                denyExtractorKeys: ["generic", " Generic "],
                keywordFilters: ["adult", "Adult"],
                blockGenericExtractorUnlessAllowlisted: true
            ),
            now: Date(timeIntervalSince1970: 1_700_000_000)
        )

        let encoded = try service.encode(bundle)
        let decoded = try service.decode(encoded)

        XCTAssertEqual(decoded.version, 1)
        XCTAssertEqual(decoded.sourceBundleIdentifier, "com.test.app")
        XCTAssertEqual(decoded.policy.allowlistDomains, ["youtube.com"])
        XCTAssertEqual(decoded.policy.denyExtractorKeys, ["generic"])
        XCTAssertEqual(decoded.policy.keywordFilters, ["adult"])
    }

    func testDecodeRejectsUnsupportedVersion() throws {
        let payload = """
        {
          "version": 2,
          "exportedAt": "2026-03-01T00:00:00Z",
          "sourceBundleIdentifier": "com.test.app",
          "safetyMode": "balanced",
          "policy": {
            "allowlistDomains": [],
            "denylistDomains": [],
            "denyExtractorKeys": [],
            "keywordFilters": [],
            "blockGenericExtractorUnlessAllowlisted": true
          }
        }
        """.data(using: .utf8)!

        let service = SafetyPolicyBundleService()
        do {
            _ = try service.decode(payload)
            XCTFail("Expected unsupported version error")
        } catch let error as SafetyPolicyBundleServiceError {
            switch error {
            case .unsupportedVersion(let version):
                XCTAssertEqual(version, 2)
            default:
                XCTFail("Unexpected error case: \(error)")
            }
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }
}
