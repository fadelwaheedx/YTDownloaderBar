import Foundation

final class LogWriter {
    private let url: URL
    private let fileHandle: FileHandle
    private let queue = DispatchQueue(label: "com.fadelwaheed.ytdownloader.logwriter")

    init(logURL: URL) throws {
        self.url = logURL
        let dir = logURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: logURL.path) {
            FileManager.default.createFile(atPath: logURL.path, contents: nil)
        }
        self.fileHandle = try FileHandle(forWritingTo: logURL)
        self.fileHandle.seekToEndOfFile()
    }

    deinit {
        queue.sync {
            try? fileHandle.close()
        }
    }

    func append(_ line: String) {
        guard let data = (line + "\n").data(using: .utf8) else { return }
        queue.sync {
            fileHandle.write(data)
        }
    }

    func tailLine() -> String? {
        queue.sync {
            guard let data = try? Data(contentsOf: url), let str = String(data: data, encoding: .utf8) else { return nil }
            return str.split(separator: "\n").last.map(String.init)
        }
    }
}
