import Foundation

struct LogRedactor {
    struct Rule {
        let pattern: String
        let replacement: String
    }

    private let rules: [Rule]

    init(rules: [Rule] = LogRedactor.defaultRules) {
        self.rules = rules
    }

    func redact(_ input: String) -> String {
        var output = input
        for rule in rules {
            output = output.replacingOccurrences(
                of: rule.pattern,
                with: rule.replacement,
                options: .regularExpression
            )
        }
        return output
    }

    private static let defaultRules: [Rule] = [
        Rule(pattern: #"https?://\S+"#, replacement: "<redacted-url>"),
        Rule(pattern: #"(?i)(https?://)([^/@\s]+)@"#, replacement: "$1<redacted>@"),
        Rule(pattern: #"/Users/[^\s]+"#, replacement: "/Users/<redacted>"),
        Rule(pattern: #"(?i)\bauthorization\s*:\s*bearer\s+\S+"#, replacement: "Authorization: <redacted>"),
        Rule(pattern: #"(?i)\bbearer\s+\S+"#, replacement: "Bearer <redacted>"),
        Rule(pattern: #"(?i)\b(cookie|cookies|cookiesfile|cookies-file|token|password)\s*[:=]\s*\S+"#, replacement: "$1=<redacted>"),
        Rule(pattern: #"(?i)(--proxy\s+)([a-z0-9]+://)([^@\s]+)@([^\s]+)"#, replacement: "$1$2<redacted>@$4")
    ]
}
