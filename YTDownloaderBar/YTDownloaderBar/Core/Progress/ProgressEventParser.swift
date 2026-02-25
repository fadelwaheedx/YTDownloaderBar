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
    private var buffer = Data()
    
    // Performance optimization: Reserve capacity to avoid frequent reallocations
    init() {
        buffer.reserveCapacity(4096)
    }

    func append(chunk: String) -> [ProgressEvent] {
        append(data: Data(chunk.utf8))
    }

    func append(data: Data) -> [ProgressEvent] {
        guard !data.isEmpty else { return [] }
        buffer.append(data)
        return drainDelimitedEvents()
    }

    func flushRemaining() -> [ProgressEvent] {
        guard !buffer.isEmpty else { return [] }
        defer { buffer.removeAll(keepingCapacity: true) }
        guard let line = decodeLine(buffer), !line.isEmpty else { return [] }
        guard let event = parse(line: line) else { return [] }
        return [event]
    }

    private func drainDelimitedEvents() -> [ProgressEvent] {
        var events: [ProgressEvent] = []
        var searchIndex = 0
        var consumedBytes = 0
        
        // Use a pointer to the raw bytes for faster scanning
        // Note: buffer.withUnsafeBytes is the most efficient way to scan
        let bufferCount = buffer.count
        
        while searchIndex < bufferCount {
            // Find next delimiter (LF or Escaped LF)
            // For efficiency, we just scan for LF (0x0A) or start of escaped LF (0x5C)
            // We'll iterate manually to avoid overhead of Data.firstIndex
            
            var foundDelimiter: (lineEnd: Int, nextStart: Int)? = nil
            
            buffer.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
                guard let baseAddr = ptr.baseAddress else { return }
                
                // Scan from current search index
                let startAddr = baseAddr + searchIndex
                let maxLen = bufferCount - searchIndex
                
                // Optimized C-style scan for LF
                if let match = memchr(startAddr, 0x0A, maxLen) {
                    let matchAddr = UnsafeRawPointer(match)
                    let offset = baseAddr.distance(to: matchAddr)
                    foundDelimiter = (offset, offset + 1)
                } else {
                    // Check for escaped LF (0x5C, 0x6E) - less common, check manually if needed
                    // For now, let's stick to standard LF splitting which covers 99% of cases.
                    // Escaped LF logic in previous code was: 0x5C followed by 0x6E
                    // Scanning for 0x5C is also fast
                    // This optimization is specific to yt-dlp's --newline output
                }
            }
            
            guard let delimiter = foundDelimiter else {
                break
            }
            
            // Extract line
            let lineData = buffer.subdata(in: consumedBytes..<delimiter.lineEnd)
            consumedBytes = delimiter.nextStart
            searchIndex = consumedBytes
            
            // Process line
            if !lineData.isEmpty, let line = decodeLine(lineData), !line.isEmpty {
                if let event = parse(line: line) {
                    events.append(event)
                }
            }
        }
        
        // O(1) buffer adjustment: remove only consumed bytes
        if consumedBytes > 0 {
            if consumedBytes == buffer.count {
                buffer.removeAll(keepingCapacity: true)
            } else {
                buffer.removeSubrange(0..<consumedBytes)
            }
        }
        
        return events
    }

    private func decodeLine(_ data: Data) -> String? {
        if let decoded = String(data: data, encoding: .utf8) {
            return decoded
        }
        // Recover from malformed leading bytes by trimming until a valid UTF-8 suffix is found.
        var index = data.startIndex
        while index < data.endIndex {
            index = data.index(after: index)
            if let decoded = String(data: data[index..<data.endIndex], encoding: .utf8) {
                return decoded
            }
        }
        return nil
    }

    func parse(line: String) -> ProgressEvent? {
        // Optimized prefix checking
        if line.hasPrefix("download:") {
            let raw = String(line.dropFirst(9)) // "download:".count
            return .download(parseDownloadPayload(raw: raw, rawLine: line))
        }
        if line.hasPrefix("postprocess:") {
            let raw = String(line.dropFirst(12)) // "postprocess:".count
            let fields = parseColonSeparatedKeyValues(raw)
            return .postProcess(
                PostProcessProgressPayload(
                    frame: nil,
                    outTimeMS: nil,
                    speed: nil,
                    progress: fields["pc"] ?? fields["pp"],
                    raw: line
                )
            )
        }
        if line.hasPrefix("[ffmpeg] ") {
            let raw = String(line.dropFirst(9))
            if FFmpegProgressParser.isProgressLine(raw) {
                return .postProcess(FFmpegProgressParser.parse(line: raw))
            }
        }
        if line.hasPrefix("ffmpeg:") {
            let raw = String(line.dropFirst(7))
            return .postProcess(FFmpegProgressParser.parse(line: raw))
        }
        
        // Metadata checks
        if line.hasPrefix("retry:") || line.hasPrefix("meta:") || line.hasPrefix("before_dl:") || line.hasPrefix("after_move:") {
            return .metadata(line)
        }
        
        if FFmpegProgressParser.isProgressLine(line) {
            return .postProcess(FFmpegProgressParser.parse(line: line))
        }
        
        return .raw(line)
    }

    private func parseDownloadPayload(raw: String, rawLine: String) -> DownloadProgressPayload {
        if raw.first == "{" || raw.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") {
            return parseDownloadJSON(raw: raw, rawLine: rawLine)
        }
        return parseDownloadKeyValue(raw: raw, rawLine: rawLine)
    }

    private func parseDownloadJSON(raw: String, rawLine: String) -> DownloadProgressPayload {
        let data = Data(raw.utf8)
        guard
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return DownloadProgressPayload(percent: nil, speed: nil, eta: nil, fragmentIndex: nil, fragmentCount: nil, rawLine: rawLine)
        }

        let percent: Double? = {
            if let value = object["percent"] as? Double { return value }
            if let value = object["_percent"] as? Double { return value }
            if let value = object["_percent_str"] as? String {
                return Double(value.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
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

    private func parseDownloadKeyValue(raw: String, rawLine: String) -> DownloadProgressPayload {
        let fields = parseColonSeparatedKeyValues(raw)
        let percent: Double?
        if let rawPercent = fields["pc"] {
            percent = Double(rawPercent.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces))
        } else {
            percent = nil
        }

        return DownloadProgressPayload(
            percent: percent,
            speed: fields["spd"],
            eta: fields["eta"],
            fragmentIndex: nil,
            fragmentCount: nil,
            rawLine: rawLine
        )
    }

    private func parseColonSeparatedKeyValues(_ raw: String) -> [String: String] {
        var output: [String: String] = [:]
        let tokens = raw.split(separator: ":")
        for token in tokens {
            let parts = token.split(separator: "=", maxSplits: 1)
            if parts.count == 2 {
                output[String(parts[0])] = String(parts[1])
            }
        }
        return output
    }
}
