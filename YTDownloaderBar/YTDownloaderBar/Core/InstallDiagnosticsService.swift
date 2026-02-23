import Foundation

final class InstallDiagnosticsService: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.install-diagnostics")
    private let logURL: URL
    private var fileHandle: FileHandle?

    init(logURL: URL) {
        self.logURL = logURL
    }

    func startSession(header: String) {
        queue.sync {
            let directory = logURL.deletingLastPathComponent()
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: logURL.path) {
                FileManager.default.createFile(atPath: logURL.path, contents: nil)
            }
            fileHandle = try? FileHandle(forWritingTo: logURL)
            fileHandle?.seekToEndOfFile()
            if let data = (header + "\n").data(using: .utf8) {
                fileHandle?.write(data)
            }
        }
    }

    func append(data: Data) {
        queue.sync {
            fileHandle?.write(data)
        }
    }

    func append(line: String) {
        guard let data = (line + "\n").data(using: .utf8) else { return }
        append(data: data)
    }

    func finishSession() {
        queue.sync {
            try? fileHandle?.close()
            fileHandle = nil
        }
    }
}
