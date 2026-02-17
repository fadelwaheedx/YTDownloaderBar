import Foundation

struct DownloadProgressPayload: Equatable {
    var percent: Double?
    var speed: String?
    var eta: String?
    var fragmentIndex: Int?
    var fragmentCount: Int?
    var rawLine: String
}

enum ProgressEvent: Equatable {
    case download(DownloadProgressPayload)
    case postProcess(PostProcessProgressPayload)
    case metadata(String)
    case raw(String)
}

final class ProgressEventParser {
    private var buffer = ""

    func append(chunk: String) -> [ProgressEvent] {
        guard !chunk.isEmpty else { return [] }
        buffer += chunk
        var events: [ProgressEvent] = []
        while let delimiterRange = nextDelimiterRange(in: buffer) {
            let line = String(buffer[..<delimiterRange.lowerBound])
            buffer.removeSubrange(buffer.startIndex..<delimiterRange.upperBound)
            guard !line.isEmpty else { continue }
            if let event = parse(line: line) {
                events.append(event)
            }
        }
        return events
    }

    func flushRemaining() -> [ProgressEvent] {
        guard !buffer.isEmpty else { return [] }
        defer { buffer = "" }
        if let event = parse(line: buffer) {
            return [event]
        }
        return []
    }

    private func nextDelimiterRange(in text: String) -> Range<String.Index>? {
        let newlineRange = text.range(of: "\n")
        let escapedRange = text.range(of: "\\n")

        switch (newlineRange, escapedRange) {
        case (nil, nil):
            return nil
        case (let only?, nil):
            return only
        case (nil, let only?):
            return only
        case (let a?, let b?):
            return a.lowerBound <= b.lowerBound ? a : b
        }
    }

    func parse(line: String) -> ProgressEvent? {
        if line.hasPrefix("download:") {
            let raw = String(line.dropFirst("download:".count))
            return .download(parseDownloadJSON(raw: raw, rawLine: line))
        }
        if line.hasPrefix("ffmpeg:") {
            let payload = FFmpegProgressParser.parse(line: String(line.dropFirst("ffmpeg:".count)))
            return .postProcess(payload)
        }
        if line.hasPrefix("[ffmpeg] ") {
            let raw = String(line.dropFirst("[ffmpeg] ".count))
            if FFmpegProgressParser.isProgressLine(raw) {
                return .postProcess(FFmpegProgressParser.parse(line: raw))
            }
        }
        if FFmpegProgressParser.isProgressLine(line) {
            return .postProcess(FFmpegProgressParser.parse(line: line))
        }
        if line.hasPrefix("meta:") {
            return .metadata(String(line.dropFirst("meta:".count)))
        }
        return .raw(line)
    }

    private func parseDownloadJSON(raw: String, rawLine: String) -> DownloadProgressPayload {
        let data = Data(raw.utf8)
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return DownloadProgressPayload(percent: nil, speed: nil, eta: nil, fragmentIndex: nil, fragmentCount: nil, rawLine: rawLine)
        }

        let percent: Double? = {
            if let value = object["percent"] as? Double {
                return value
            }
            if let value = object["_percent"] as? Double {
                return value
            }
            if let value = object["_percent_str"] as? String {
                let trimmed = value.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
                return Double(trimmed)
            }
            return nil
        }()

        let fragmentIndex = object["fragment_index"] as? Int
        let fragmentCount = object["fragment_count"] as? Int
        let speed = (object["speed"] as? String) ?? (object["_speed_str"] as? String)
        let eta = (object["eta"] as? String) ?? (object["_eta_str"] as? String)

        return DownloadProgressPayload(
            percent: percent,
            speed: speed,
            eta: eta,
            fragmentIndex: fragmentIndex,
            fragmentCount: fragmentCount,
            rawLine: rawLine
        )
    }
}
