import Foundation
import Darwin

struct FormatInspectorOption: Identifiable, Equatable {
    let formatID: String
    let ext: String
    let resolution: String
    let note: String

    var id: String {
        "\(formatID)|\(ext)|\(resolution)|\(note)"
    }
}

enum FormatInspectorError: LocalizedError, Equatable {
    case ytDlpUnavailable
    case commandFailed
    case timedOut
    case noFormatsDetected

    var errorDescription: String? {
        switch self {
        case .ytDlpUnavailable:
            return "yt-dlp is unavailable for format inspection."
        case .commandFailed:
            return "yt-dlp format inspection command failed."
        case .timedOut:
            return "Format inspection timed out."
        case .noFormatsDetected:
            return "No formats detected."
        }
    }
}

protocol FormatInspecting {
    func inspect(url: String, ytDlpURL: URL?) async throws -> [FormatInspectorOption]
}

final class FormatInspectorService: FormatInspecting, @unchecked Sendable {
    private let timeoutSeconds: TimeInterval

    init(timeoutSeconds: TimeInterval = 8.0) {
        self.timeoutSeconds = timeoutSeconds
    }

    func inspect(url: String, ytDlpURL: URL?) async throws -> [FormatInspectorOption] {
        guard let ytDlpURL else {
            throw FormatInspectorError.ytDlpUnavailable
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let options = try self.runInspection(url: url, ytDlpURL: ytDlpURL)
                    continuation.resume(returning: options)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func runInspection(url: String, ytDlpURL: URL) throws -> [FormatInspectorOption] {
        let process = Process()
        process.executableURL = ytDlpURL
        process.arguments = ["-F", "--no-warnings", "--no-color", "--", url]

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }

        do {
            try process.run()
        } catch {
            throw FormatInspectorError.commandFailed
        }

        let timedOut = semaphore.wait(timeout: .now() + timeoutSeconds) == .timedOut
        if timedOut {
            process.terminate()
            let terminatedGracefully = semaphore.wait(timeout: .now() + 0.3) != .timedOut
            if !terminatedGracefully, process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            throw FormatInspectorError.timedOut
        }

        process.terminationHandler = nil
        let outData = stdout.fileHandleForReading.readDataToEndOfFile()
        let errData = stderr.fileHandleForReading.readDataToEndOfFile()

        if process.terminationStatus != 0 {
            let hasAnyOutput = !outData.isEmpty || !errData.isEmpty
            if !hasAnyOutput {
                throw FormatInspectorError.commandFailed
            }
        }

        guard let output = String(data: outData, encoding: .utf8), !output.isEmpty else {
            throw FormatInspectorError.noFormatsDetected
        }

        let parsed = parseFormatTable(output)
        guard !parsed.isEmpty else {
            throw FormatInspectorError.noFormatsDetected
        }
        return parsed
    }

    private func parseFormatTable(_ output: String) -> [FormatInspectorOption] {
        var options: [FormatInspectorOption] = []
        let lines = output.split(whereSeparator: \.isNewline)

        for line in lines {
            let text = String(line)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if text.hasPrefix("[") || text.lowercased().hasPrefix("id ") || text.lowercased().contains("format code") {
                continue
            }

            let parts = text.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: \.isWhitespace)
            guard parts.count >= 3 else { continue }

            let formatID = String(parts[0])
            if formatID.lowercased() == "id" || formatID.lowercased() == "format" {
                continue
            }
            let ext = String(parts[1])
            let resolution = String(parts[2])
            let note = parts.count > 3 ? String(parts[3]) : ""
            options.append(
                FormatInspectorOption(
                    formatID: formatID,
                    ext: ext,
                    resolution: resolution,
                    note: note
                )
            )
        }

        return options
    }
}
