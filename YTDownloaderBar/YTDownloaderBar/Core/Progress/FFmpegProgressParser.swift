import Foundation

struct PostProcessProgressPayload: Equatable {
    var frame: String?
    var outTimeMS: String?
    var speed: String?
    var progress: String?
    var raw: String
}

enum FFmpegProgressParser {
    static func isProgressLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.contains("=") else { return false }
        let knownPrefixes = ["frame=", "out_time_ms=", "out_time=", "speed=", "progress="]
        if knownPrefixes.contains(where: { trimmed.hasPrefix($0) }) {
            return true
        }
        let tokens = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        return tokens.contains { token in
            knownPrefixes.contains(where: { token.hasPrefix($0) })
        }
    }

    static func parse(line: String) -> PostProcessProgressPayload {
        var fields: [String: String] = [:]
        let tokens = line
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
        for token in tokens {
            let parts = token.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            fields[parts[0]] = parts[1]
        }

        // ffmpeg -progress typically emits one key=value per line.
        if fields.isEmpty, let eq = line.firstIndex(of: "=") {
            let key = String(line[..<eq]).trimmingCharacters(in: .whitespacesAndNewlines)
            let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                fields[key] = value
            }
        }
        return PostProcessProgressPayload(
            frame: fields["frame"],
            outTimeMS: fields["out_time_ms"],
            speed: fields["speed"],
            progress: fields["progress"],
            raw: line
        )
    }
}
