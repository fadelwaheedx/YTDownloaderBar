import Foundation

struct URLParser {
    static func split(raw: String) -> [String] {
        let separators = CharacterSet.whitespacesAndNewlines
        return raw.components(separatedBy: separators).filter { !$0.isEmpty }
    }

    static func validate(_ urls: [String]) -> Bool {
        for u in urls {
            if u.hasPrefix("http://") || u.hasPrefix("https://") || u.contains("://") {
                continue
            }
            return false
        }
        return true
    }
}
