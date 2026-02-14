import Foundation

struct PostProcessProgressPayload: Equatable {
    var frame: String?
    var outTimeMS: String?
    var speed: String?
    var progress: String?
    var raw: String
}

enum FFmpegProgressParser {
    static func parse(line: String) -> PostProcessProgressPayload {
        var fields: [String: String] = [:]
        let tokens = line.split(separator: " ").map(String.init)
        for token in tokens {
            let parts = token.split(separator: "=", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            fields[parts[0]] = parts[1]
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
