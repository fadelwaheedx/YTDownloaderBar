import Foundation

struct SupportBundleRequest {
    let debugInfoPayload: String
    let installLogURL: URL?
    let runLogURL: URL?
    let maximumFileBytes: Int

    init(
        debugInfoPayload: String,
        installLogURL: URL?,
        runLogURL: URL?,
        maximumFileBytes: Int = 1_000_000
    ) {
        self.debugInfoPayload = debugInfoPayload
        self.installLogURL = installLogURL
        self.runLogURL = runLogURL
        self.maximumFileBytes = max(16_384, maximumFileBytes)
    }
}

final class SupportBundleBuilder {
    private let fileManager: FileManager
    private let nowProvider: () -> Date
    private let redactor: LogRedactor

    init(
        fileManager: FileManager = .default,
        nowProvider: @escaping () -> Date = Date.init,
        redactor: LogRedactor = LogRedactor()
    ) {
        self.fileManager = fileManager
        self.nowProvider = nowProvider
        self.redactor = redactor
    }

    func exportBundle(request: SupportBundleRequest) throws -> URL {
        let timestamp = ISO8601DateFormatter().string(from: nowProvider()).replacingOccurrences(of: ":", with: "-")
        let bundleURL = fileManager.temporaryDirectory
            .appendingPathComponent("YTDownloaderBar-Support-\(timestamp)", isDirectory: true)
        try fileManager.createDirectory(at: bundleURL, withIntermediateDirectories: true)

        let debugInfoURL = bundleURL.appendingPathComponent("debug-info.txt")
        try redactedBoundedText(request.debugInfoPayload, maxBytes: request.maximumFileBytes)
            .write(to: debugInfoURL, atomically: true, encoding: .utf8)

        if let installLogURL = request.installLogURL, fileManager.fileExists(atPath: installLogURL.path) {
            let destination = bundleURL.appendingPathComponent("install.log")
            try writeRedactedCopy(from: installLogURL, to: destination, maxBytes: request.maximumFileBytes)
        }

        if let runLogURL = request.runLogURL, fileManager.fileExists(atPath: runLogURL.path) {
            let destination = bundleURL.appendingPathComponent("yt-dlp.log")
            try writeRedactedCopy(from: runLogURL, to: destination, maxBytes: request.maximumFileBytes)
        }

        return bundleURL
    }

    private func writeRedactedCopy(from sourceURL: URL, to destinationURL: URL, maxBytes: Int) throws {
        let text = (try? String(contentsOf: sourceURL, encoding: .utf8)) ?? ""
        let output = redactedBoundedText(text, maxBytes: maxBytes)
        try output.write(to: destinationURL, atomically: true, encoding: .utf8)
    }

    private func redactedBoundedText(_ input: String, maxBytes: Int) -> String {
        let sanitized = redactor.redact(input)
        guard let data = sanitized.data(using: .utf8), data.count > maxBytes else {
            return sanitized
        }
        let suffixBytes = max(4_096, maxBytes - 256)
        let tail = data.suffix(suffixBytes)
        let tailText = String(data: tail, encoding: .utf8) ?? "<redacted>"
        return "[truncated]\n" + tailText
    }
}
