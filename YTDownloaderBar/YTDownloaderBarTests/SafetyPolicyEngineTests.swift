import XCTest
@testable import YT_Downloader

final class SafetyPolicyEngineTests: XCTestCase {
    private let engine = SafetyPolicyEngine()

    func testOffModeAllowsBlockedAdultURL() {
        let context = SafetyEvaluationContext(url: "https://www.pornhub.com/view_video.php?viewkey=abc")
        let result = engine.evaluate(mode: .off, policy: .default, context: context)

        XCTAssertEqual(result.decision, .allow)
        XCTAssertEqual(result.reasonCode, .none)
    }

    func testBalancedBlocksAdultHeuristic() {
        let context = SafetyEvaluationContext(url: "https://www.pornhub.com/view_video.php?viewkey=abc")
        let result = engine.evaluate(mode: .balanced, policy: .default, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .adultDomainHeuristic)
    }

    func testStrictBlocksWhenAllowlistIsEmpty() {
        let context = SafetyEvaluationContext(url: "https://www.youtube.com/watch?v=123")
        let result = engine.evaluate(mode: .strictAllowlistOnly, policy: .default, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .strictAllowlistNotConfigured)
    }

    func testStrictAllowsAllowlistedDomain() {
        let policy = SafetyPolicySettings(
            allowlistDomains: ["youtube.com"],
            denylistDomains: [],
            denyExtractorKeys: [],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(url: "https://www.youtube.com/watch?v=123")

        let result = engine.evaluate(mode: .strictAllowlistOnly, policy: policy, context: context)

        XCTAssertEqual(result.decision, .allow)
    }

    func testStrictBlocksGenericExtractorWhenConfigured() {
        let policy = SafetyPolicySettings(
            allowlistDomains: ["youtube.com"],
            denylistDomains: [],
            denyExtractorKeys: [],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(
            url: "https://www.youtube.com/watch?v=123",
            extractorKey: "Generic",
            usedGenericExtractor: true
        )

        let result = engine.evaluate(mode: .strictAllowlistOnly, policy: policy, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .strictGenericExtractorBlocked)
    }

    func testBalancedBlocksExplicitExtractorDenylist() {
        let policy = SafetyPolicySettings(
            allowlistDomains: [],
            denylistDomains: [],
            denyExtractorKeys: ["youtube"],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(
            url: "https://www.youtube.com/watch?v=123",
            extractorKey: "Youtube"
        )

        let result = engine.evaluate(mode: .balanced, policy: policy, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .explicitDenylistExtractor)
    }

    func testBalancedBlocksKeywordFilter() {
        let policy = SafetyPolicySettings(
            allowlistDomains: [],
            denylistDomains: [],
            denyExtractorKeys: [],
            keywordFilters: ["vipprivate"],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(
            url: "https://example.com/watch",
            title: "VIPPrivate trailer"
        )

        let result = engine.evaluate(mode: .balanced, policy: policy, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .explicitKeywordMatch)
        XCTAssertEqual(result.matchedValue, "vipprivate")
    }

    func testBalancedBlocksExplicitDenylistDomain() {
        let policy = SafetyPolicySettings(
            allowlistDomains: [],
            denylistDomains: ["example.com"],
            denyExtractorKeys: [],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(url: "https://www.example.com/watch?v=123")

        let result = engine.evaluate(mode: .balanced, policy: policy, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .explicitDenylistDomain)
    }

    func testResolvedDomainIsUsedForRedirectBlocking() {
        let policy = SafetyPolicySettings(
            allowlistDomains: [],
            denylistDomains: ["adult.example"],
            denyExtractorKeys: [],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(
            url: "https://safe-shortener.example/abc123",
            resolvedDomain: "adult.example"
        )

        let result = engine.evaluate(mode: .balanced, policy: policy, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .explicitDenylistDomain)
        XCTAssertEqual(result.matchedValue, "adult.example")
    }

    func testAgeRestrictedContentIsBlockedInBalancedMode() {
        let context = SafetyEvaluationContext(
            url: "https://www.youtube.com/watch?v=123",
            ageLimit: 18
        )

        let result = engine.evaluate(mode: .balanced, policy: .default, context: context)

        XCTAssertEqual(result.decision, .block)
        XCTAssertEqual(result.reasonCode, .ageRestricted)
    }

    func testStrictAllowlistMatchesSubdomains() {
        let policy = SafetyPolicySettings(
            allowlistDomains: ["youtube.com"],
            denylistDomains: [],
            denyExtractorKeys: [],
            keywordFilters: [],
            blockGenericExtractorUnlessAllowlisted: true
        )
        let context = SafetyEvaluationContext(url: "https://m.youtube.com/watch?v=123")

        let result = engine.evaluate(mode: .strictAllowlistOnly, policy: policy, context: context)

        XCTAssertEqual(result.decision, .allow)
    }
}
