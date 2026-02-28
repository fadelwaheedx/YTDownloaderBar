import Foundation
import Darwin

protocol SitePreflighting {
    func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot
}

final class SitePreflightService: SitePreflighting, @unchecked Sendable {
    private let timeoutSeconds: TimeInterval
    private let capabilityDeriver: SiteCapabilityDeriving

    init(timeoutSeconds: TimeInterval = 8.0, capabilityDeriver: SiteCapabilityDeriving = SiteCapabilityDeriver()) {
        self.timeoutSeconds = timeoutSeconds
        self.capabilityDeriver = capabilityDeriver
    }

    func probe(url: String, ytDlpURL: URL?) async -> SiteCapabilitySnapshot {
        guard let ytDlpURL else {
            return heuristicSnapshot(for: url)
        }

        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: self.runProbe(url: url, ytDlpURL: ytDlpURL))
            }
        }
    }

    private func runProbe(url: String, ytDlpURL: URL) -> SiteCapabilitySnapshot {
        if let snapshot = runProbeOnce(url: url, ytDlpURL: ytDlpURL) {
            return snapshot
        }
        Thread.sleep(forTimeInterval: 0.2)
        if let snapshot = runProbeOnce(url: url, ytDlpURL: ytDlpURL) {
            return snapshot
        }
        return heuristicSnapshot(for: url)
    }

    private func runProbeOnce(url: String, ytDlpURL: URL) -> SiteCapabilitySnapshot? {
        let process = Process()
        process.executableURL = ytDlpURL
        process.arguments = ["--dump-single-json", "--skip-download", "--no-color", "--no-warnings", "--", url]

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let completion = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in completion.signal() }

        do {
            try process.run()
        } catch {
            return nil
        }

        let timedOut = completion.wait(timeout: .now() + timeoutSeconds) == .timedOut
        if timedOut {
            process.terminate()
            let terminatedGracefully = completion.wait(timeout: .now() + 0.5) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
        }
        process.terminationHandler = nil
        if process.isRunning {
            process.waitUntilExit()
        }

        let data = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        guard !data.isEmpty else {
            return nil
        }
        return parseSnapshot(data: data, fallbackURL: url)
    }

    private func parseSnapshot(data: Data, fallbackURL: String) -> SiteCapabilitySnapshot? {
        let object: [String: Any]
        if let parsed = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            object = parsed
        } else if
            let text = String(data: data, encoding: .utf8),
            let parsed = parseLastJSONObject(from: text)
        {
            object = parsed
        } else {
            return nil
        }

        return capabilityDeriver.derive(from: object, fallbackURL: fallbackURL)
    }

    private func heuristicSnapshot(for url: String) -> SiteCapabilitySnapshot {
        let components = URLComponents(string: url)
        let queryItems = components?.queryItems ?? []
        let hasListQuery = queryItems.contains(where: { $0.name.lowercased() == "list" && !($0.value ?? "").isEmpty })
        let path = components?.path.lowercased() ?? ""
        let host = components?.host?.lowercased()
        let looksLive = path.contains("/live") || queryItems.contains(where: { $0.name.lowercased().contains("live") })

        return SiteCapabilitySnapshot(
            siteName: host,
            extractorKey: nil,
            domain: host,
            isPlaylistDetected: hasListQuery || path.contains("playlist"),
            playlistCount: nil,
            isLive: looksLive,
            hasFormats: false,
            hasSeparateAV: false,
            hasSubtitles: false,
            hasAutoCaptions: false,
            hasChapters: false,
            hasThumbnails: false,
            hasMetadataFields: true,
            authLikelyRequired: false,
            confidence: .unknown,
            title: nil,
            descriptionText: nil,
            tags: [],
            ageLimit: nil
        )
    }

    private func parseLastJSONObject(from text: String) -> [String: Any]? {
        let lines = text.split(whereSeparator: \.isNewline)
        for line in lines.reversed() {
            let trimmed = String(line).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let data = trimmed.data(using: .utf8) else { continue }
            guard let json = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let object = json as? [String: Any] {
                return object
            }
        }
        return nil
    }
}
