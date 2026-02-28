import XCTest
@testable import YT_Downloader

final class EJSComponentPolicyTests: XCTestCase {
    private func makePolicyFile(content: String) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ejs-policy-\(UUID().uuidString).json")
        try? content.data(using: .utf8)?.write(to: url)
        return url
    }

    func testValidateSucceedsForTrustedComponentAndHost() {
        let policyURL = makePolicyFile(content: """
{
  "policyVersion": 1,
  "keySetVersion": "v2",
  "allowedRemoteComponents": ["ejs:github"],
  "allowedHosts": ["github.com"]
}
""")

        let policy = EJSComponentPolicy(policyURL: policyURL, minimumKeySetVersion: "v1")
        let result = policy.validate(remoteComponent: "ejs:github", sourceHost: "github.com")

        switch result {
        case .success(let value):
            XCTAssertEqual(value.keySetVersion, "v2")
        case .failure(let error):
            XCTFail("Unexpected failure: \(error)")
        }
    }

    func testValidateFailsWhenPolicyIsMissing() {
        let missingURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("no-such-ejs-policy-\(UUID().uuidString).json")
        let policy = EJSComponentPolicy(policyURL: missingURL, minimumKeySetVersion: "v1")

        let result = policy.validate(remoteComponent: "ejs:github", sourceHost: "github.com")
        XCTAssertEqual(result, .failure(.trustPolicyUnavailable))
    }

    func testValidateFailsOnUntrustedHost() {
        let policyURL = makePolicyFile(content: """
{
  "policyVersion": 1,
  "keySetVersion": "v1",
  "allowedRemoteComponents": ["ejs:github"],
  "allowedHosts": ["raw.githubusercontent.com"]
}
""")
        let policy = EJSComponentPolicy(policyURL: policyURL, minimumKeySetVersion: "v1")

        let result = policy.validate(remoteComponent: "ejs:github", sourceHost: "github.com")
        XCTAssertEqual(result, .failure(.untrustedHost))
    }
}
