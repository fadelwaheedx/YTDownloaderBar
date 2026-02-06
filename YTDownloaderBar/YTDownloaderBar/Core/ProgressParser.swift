import Foundation

struct ProgressUpdate {
    var percent: Double?
    var eta: String?
    var speed: String?
    var rawLine: String
}

final class ProgressParser {
    // Example: [download]  12.3% of 4.85MiB at 1.20MiB/s ETA 00:10
    func parse(line: String) -> ProgressUpdate? {
        guard line.contains("[download]") else { return nil }
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        var update = ProgressUpdate(percent: nil, eta: nil, speed: nil, rawLine: trimmed)

        if let percentRange = trimmed.range(of: "%") {
            let prefix = trimmed[..<percentRange.lowerBound]
            if let lastNumber = prefix.split(separator: " ").last,
               let p = Double(lastNumber) {
                update.percent = p
            }
        }

        if let etaRange = trimmed.range(of: "ETA") {
            let etaPart = trimmed[etaRange.upperBound...].trimmingCharacters(in: .whitespaces)
            update.eta = etaPart.split(separator: " ").first.map(String.init)
        }

        if let atRange = trimmed.range(of: " at ") {
            let afterAt = trimmed[atRange.upperBound...]
            update.speed = afterAt.split(separator: " ").first.map(String.init)
        }

        return update
    }
}
