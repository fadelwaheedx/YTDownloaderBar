import Foundation

struct EJSTrustPolicy: Codable, Equatable {
    var policyVersion: Int
    var keySetVersion: String
    var allowedRemoteComponents: [String]
    var allowedHosts: [String]

    static let strictDefault = EJSTrustPolicy(
        policyVersion: 1,
        keySetVersion: "v1",
        allowedRemoteComponents: ["ejs:github"],
        allowedHosts: ["github.com", "raw.githubusercontent.com"]
    )
}

enum EJSTrustValidationError: Error, Equatable {
    case trustPolicyUnavailable
    case keySetMismatch
    case untrustedRemoteComponent
    case untrustedHost

    var userMessage: String {
        switch self {
        case .trustPolicyUnavailable:
            return "EJS trust policy is unavailable. Update app to refresh trust policy."
        case .keySetMismatch:
            return "EJS trust key rotation mismatch. Update app to refresh trust policy."
        case .untrustedRemoteComponent:
            return "EJS remote component is not trusted by policy."
        case .untrustedHost:
            return "EJS trust host is not allowlisted by policy."
        }
    }
}

protocol EJSTrustPolicyValidating {
    func validate(remoteComponent: String, sourceHost: String) -> Result<EJSTrustPolicy, EJSTrustValidationError>
}

final class EJSComponentPolicy: EJSTrustPolicyValidating {
    private let policyURL: URL?
    private let minimumKeySetVersion: String

    init(
        policyURL: URL? = Bundle.main.url(forResource: "ejs-trust-policy", withExtension: "json"),
        minimumKeySetVersion: String = "v1"
    ) {
        self.policyURL = policyURL
        self.minimumKeySetVersion = minimumKeySetVersion
    }

    func validate(remoteComponent: String = "ejs:github", sourceHost: String = "github.com") -> Result<EJSTrustPolicy, EJSTrustValidationError> {
        guard let policy = loadPolicy() else {
            return .failure(.trustPolicyUnavailable)
        }

        guard comparePolicyKeyVersion(policy.keySetVersion, minimumKeySetVersion) >= 0 else {
            return .failure(.keySetMismatch)
        }

        guard policy.allowedRemoteComponents.contains(remoteComponent) else {
            return .failure(.untrustedRemoteComponent)
        }

        let normalizedHost = sourceHost
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let trustedHosts = Set(policy.allowedHosts.map { $0.lowercased() })
        guard trustedHosts.contains(normalizedHost) else {
            return .failure(.untrustedHost)
        }

        return .success(policy)
    }

    private func loadPolicy() -> EJSTrustPolicy? {
        guard let policyURL,
              let data = try? Data(contentsOf: policyURL),
              let policy = try? JSONDecoder().decode(EJSTrustPolicy.self, from: data)
        else {
            return nil
        }
        return policy
    }

    private func comparePolicyKeyVersion(_ lhs: String, _ rhs: String) -> Int {
        let left = numericSuffix(lhs)
        let right = numericSuffix(rhs)
        if left == right { return 0 }
        return left > right ? 1 : -1
    }

    private func numericSuffix(_ value: String) -> Int {
        let digits = value.filter { $0.isNumber }
        return Int(digits) ?? 0
    }
}
