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
    case throttled(retryAfter: TimeInterval?)
    case transientHTTPStatus(Int)
    case verificationFailed
    case healthCheckFailed
    case manifestUnconfigured(channel: EngineChannel)
}

protocol EngineUpdating {
    func checkLatestRelease(channel: EngineChannel, etag: String?) async throws -> EngineCheckResult
    func applyUpdate(_ descriptor: EngineReleaseDescriptor, channel: EngineChannel) async throws -> EngineInstallResult
}

final class EngineUpdateService {
    private static let maxReleaseCheckAttempts = 3

    private let fileManager: FileManager
    private let urlSession: URLSession
    private var manifestVerifier: EngineManifestVerifier
    private let manifestVerifierRefresher: (() -> EngineManifestVerifier?)?
    private let installCoordinator: EngineInstallCoordinator
    private let nowProvider: () -> Date
    private let sleep: @Sendable (TimeInterval) async -> Void

    init(
        fileManager: FileManager,
        urlSession: URLSession,
        manifestVerifier: EngineManifestVerifier,
        manifestVerifierRefresher: (() -> EngineManifestVerifier?)? = nil,
        installCoordinator: EngineInstallCoordinator,
        nowProvider: @escaping () -> Date,
        sleep: @escaping @Sendable (TimeInterval) async -> Void = { delay in
            guard delay > 0 else { return }
            let nanoseconds = UInt64((delay * 1_000_000_000).rounded())
            try? await Task.sleep(nanoseconds: nanoseconds)
        }
    ) {
        self.fileManager = fileManager
        self.urlSession = urlSession
        self.manifestVerifier = manifestVerifier
        self.manifestVerifierRefresher = manifestVerifierRefresher
        self.installCoordinator = installCoordinator
        self.nowProvider = nowProvider
        self.sleep = sleep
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
        guard ensureManifestConfigured(channel: channel) else {
            throw EngineUpdateError.manifestUnconfigured(channel: channel)
        }
        let request = try buildLatestReleaseRequest(channel: channel, etag: etag)
        var attempt = 1
        while true {
            do {
                return try await checkLatestReleaseOnce(
                    request: request,
                    channel: channel,
                    fallbackETag: etag
                )
            } catch EngineUpdateError.throttled(let retryAfter) {
                guard attempt < Self.maxReleaseCheckAttempts else { throw EngineUpdateError.throttled(retryAfter: retryAfter) }
                let delay = max(retryAfter ?? Self.backoffDelay(for: attempt), 1)
                await sleep(delay)
                attempt += 1
            } catch EngineUpdateError.transientHTTPStatus(let statusCode) {
                guard attempt < Self.maxReleaseCheckAttempts else { throw EngineUpdateError.transientHTTPStatus(statusCode) }
                await sleep(Self.backoffDelay(for: attempt))
                attempt += 1
            } catch {
                if isTransientNetworkError(error), attempt < Self.maxReleaseCheckAttempts {
                    await sleep(Self.backoffDelay(for: attempt))
                    attempt += 1
                    continue
                }
                throw error
            }
        }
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
            if installResult.previousBinaryURL != nil {
                try? installCoordinator.rollback(channel: channel)
            } else {
                try? fileManager.removeItem(at: installResult.binaryURL)
            }
            throw EngineUpdateError.healthCheckFailed
        }
        return installResult
    }

    private func checkLatestReleaseOnce(
        request: URLRequest,
        channel: EngineChannel,
        fallbackETag: String?
    ) async throws -> EngineCheckResult {
        let (data, response) = try await urlSession.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw EngineUpdateError.invalidResponse
        }

        if http.statusCode == 304 {
            return .upToDate(etag: http.value(forHTTPHeaderField: "ETag") ?? fallbackETag)
        }

        if let throttledError = rateLimitError(from: http) {
            throw throttledError
        }
        if (500...599).contains(http.statusCode) {
            throw EngineUpdateError.transientHTTPStatus(http.statusCode)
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

        // Only surface updates that are present in the signed manifest. If the in-memory
        // manifest is stale, refresh from disk and retry verification once.
        guard verifyReleaseFromManifest(channel: channel, version: tag, downloadURL: url.absoluteString) else {
            throw EngineUpdateError.verificationFailed
        }

        return .updateAvailable(
            EngineReleaseDescriptor(
                version: tag,
                downloadURL: url,
                etag: http.value(forHTTPHeaderField: "ETag")
            )
        )
    }

    private func rateLimitError(from response: HTTPURLResponse) -> EngineUpdateError? {
        guard response.statusCode == 429 || response.statusCode == 403 else {
            return nil
        }
        let remaining = response.value(forHTTPHeaderField: "X-RateLimit-Remaining")
        if response.statusCode == 403 && remaining != "0" {
            return nil
        }

        if let retryAfterRaw = response.value(forHTTPHeaderField: "Retry-After"),
           let retryAfter = TimeInterval(retryAfterRaw), retryAfter > 0 {
            return .throttled(retryAfter: retryAfter)
        }

        if let resetRaw = response.value(forHTTPHeaderField: "X-RateLimit-Reset"),
           let reset = TimeInterval(resetRaw) {
            let delay = max(0, reset - nowProvider().timeIntervalSince1970)
            return .throttled(retryAfter: delay)
        }

        return .throttled(retryAfter: nil)
    }

    private func isTransientNetworkError(_ error: Error) -> Bool {
        guard let urlError = error as? URLError else { return false }
        switch urlError.code {
        case .timedOut, .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed, .notConnectedToInternet:
            return true
        default:
            return false
        }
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

    private func verifyReleaseFromManifest(channel: EngineChannel, version: String, downloadURL: String) -> Bool {
        if manifestContainsRelease(channel: channel, version: version, downloadURL: downloadURL, verifier: manifestVerifier) {
            return true
        }
        guard let refreshedVerifier = manifestVerifierRefresher?() else {
            return false
        }
        manifestVerifier = refreshedVerifier
        return manifestContainsRelease(channel: channel, version: version, downloadURL: downloadURL, verifier: refreshedVerifier)
    }

    private func manifestContainsRelease(
        channel: EngineChannel,
        version: String,
        downloadURL: String,
        verifier: EngineManifestVerifier
    ) -> Bool {
        guard let record = verifier.versionRecord(channel: channel, version: version) else {
            return false
        }
        return record.url == downloadURL
    }

    private func ensureManifestConfigured(channel: EngineChannel) -> Bool {
        if manifestVerifier.hasConfiguredVersions(for: channel) {
            return true
        }
        guard let refreshedVerifier = manifestVerifierRefresher?() else {
            return false
        }
        manifestVerifier = refreshedVerifier
        return refreshedVerifier.hasConfiguredVersions(for: channel)
    }
}

extension EngineUpdateService: EngineUpdating {}
