import Foundation

struct EngineReleaseDescriptor: Equatable {
    let version: String
    let downloadURL: URL
    let etag: String?
}

enum EngineCheckResult: Equatable {
    case upToDate(etag: String?)
    case updateAvailable(EngineReleaseDescriptor)
}

enum EngineUpdateError: Error {
    case invalidResponse
    case missingAsset
    case invalidAssetURL
    case verificationFailed
    case healthCheckFailed
}

final class EngineUpdateService {
    private let fileManager: FileManager
    private let urlSession: URLSession
    private let manifestVerifier: EngineManifestVerifier
    private let installCoordinator: EngineInstallCoordinator
    private let nowProvider: () -> Date

    init(
        fileManager: FileManager,
        urlSession: URLSession,
        manifestVerifier: EngineManifestVerifier,
        installCoordinator: EngineInstallCoordinator,
        nowProvider: @escaping () -> Date
    ) {
        self.fileManager = fileManager
        self.urlSession = urlSession
        self.manifestVerifier = manifestVerifier
        self.installCoordinator = installCoordinator
        self.nowProvider = nowProvider
    }

    static func backoffDelay(for failureCount: Int) -> TimeInterval {
        guard failureCount > 0 else { return 0 }
        let delay = pow(2.0, Double(failureCount - 1)) * 5.0
        return min(delay, 600)
    }

    func buildLatestReleaseRequest(channel: EngineChannel, etag: String?) throws -> URLRequest {
        let endpoint: String
        switch channel {
        case .stable:
            endpoint = "https://api.github.com/repos/yt-dlp/yt-dlp/releases/latest"
        case .nightly:
            endpoint = "https://api.github.com/repos/yt-dlp/yt-dlp/releases/tags/nightly"
        }
        guard let url = URL(string: endpoint) else {
            throw EngineUpdateError.invalidResponse
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("YTDownloaderBar/1.0", forHTTPHeaderField: "User-Agent")
        if let etag, !etag.isEmpty {
            request.setValue(etag, forHTTPHeaderField: "If-None-Match")
        }
        return request
    }

    func checkLatestRelease(channel: EngineChannel, etag: String?) async throws -> EngineCheckResult {
        let request = try buildLatestReleaseRequest(channel: channel, etag: etag)
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw EngineUpdateError.invalidResponse
        }

        if http.statusCode == 304 {
            return .upToDate(etag: http.value(forHTTPHeaderField: "ETag") ?? etag)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw EngineUpdateError.invalidResponse
        }

        let payload = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard
            let tag = payload?["tag_name"] as? String,
            let assets = payload?["assets"] as? [[String: Any]]
        else {
            throw EngineUpdateError.invalidResponse
        }

        guard let selected = selectAsset(from: assets) else {
            throw EngineUpdateError.missingAsset
        }
        guard
            let urlString = selected["browser_download_url"] as? String,
            let url = URL(string: urlString)
        else {
            throw EngineUpdateError.invalidAssetURL
        }
        return .updateAvailable(
            EngineReleaseDescriptor(
                version: tag,
                downloadURL: url,
                etag: http.value(forHTTPHeaderField: "ETag")
            )
        )
    }

    @discardableResult
    func applyUpdate(_ descriptor: EngineReleaseDescriptor, channel: EngineChannel) async throws -> EngineInstallResult {
        let request = URLRequest(url: descriptor.downloadURL)
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw EngineUpdateError.invalidResponse
        }

        do {
            _ = try manifestVerifier.verify(
                downloadedData: data,
                channel: channel,
                version: descriptor.version,
                sourceURL: descriptor.downloadURL
            )
        } catch {
            throw EngineUpdateError.verificationFailed
        }

        let installResult = try installCoordinator.install(downloadedBinaryData: data, channel: channel)
        if !installCoordinator.performHealthCheck(binaryURL: installResult.binaryURL) {
            try? installCoordinator.rollback(channel: channel)
            throw EngineUpdateError.healthCheckFailed
        }
        return installResult
    }

    private func selectAsset(from assets: [[String: Any]]) -> [String: Any]? {
        let preferred = assets.first {
            let name = (($0["name"] as? String) ?? "").lowercased()
            return name.contains("yt-dlp") && name.contains("macos") && !name.contains(".sig")
        }
        if let preferred { return preferred }
        return assets.first {
            let name = (($0["name"] as? String) ?? "").lowercased()
            return name == "yt-dlp" || name.hasPrefix("yt-dlp_")
        }
    }
}
