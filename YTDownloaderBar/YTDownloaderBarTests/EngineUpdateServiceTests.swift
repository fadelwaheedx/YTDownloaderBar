import XCTest
@testable import YT_Downloader

private final class MockURLProtocol: URLProtocol {
    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private final class SleepRecorder {
    private(set) var values: [TimeInterval] = []
    func record(_ delay: TimeInterval) async {
        values.append(delay)
    }
}

final class EngineUpdateServiceTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.requestHandler = nil
        super.tearDown()
    }

    func testBuildReleaseRequestSetsIfNoneMatch() throws {
        let service = try makeService()

        let request = try service.buildLatestReleaseRequest(channel: .stable, etag: "\"abc\"")

        XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "\"abc\"")
        XCTAssertEqual(request.httpMethod, "GET")
    }

    func testCheckLatestReleaseReturns304FallbackETagWhenHeaderMissing() async throws {
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let response = HTTPURLResponse(url: url, statusCode: 304, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let service = try makeService()
        let result = try await service.checkLatestRelease(channel: .stable, etag: "\"cached-etag\"")

        guard case .upToDate(let etag) = result else {
            return XCTFail("Expected upToDate")
        }
        XCTAssertEqual(etag, "\"cached-etag\"")
    }

    func testBackoffDelayIncreasesWithAttempts() {
        XCTAssertEqual(EngineUpdateService.backoffDelay(for: 0), 0)
        XCTAssertGreaterThan(EngineUpdateService.backoffDelay(for: 2), EngineUpdateService.backoffDelay(for: 1))
        XCTAssertLessThanOrEqual(EngineUpdateService.backoffDelay(for: 20), 600)
    }

    func testCheckLatestReleaseFailsFastWhenManifestChannelIsUnconfigured() async throws {
        var didHitNetwork = false
        MockURLProtocol.requestHandler = { request in
            didHitNetwork = true
            let url = try XCTUnwrap(request.url)
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, Data())
        }

        let manifest = EngineManifest(
            generatedAt: "2026-02-14T00:00:00Z",
            channels: [EngineChannelManifest(channel: .stable, versions: [])]
        )
        let service = try makeService(manifest: manifest)
        do {
            _ = try await service.checkLatestRelease(channel: .stable, etag: nil)
            XCTFail("Expected manifest-unconfigured failure")
        } catch EngineUpdateError.manifestUnconfigured(let channel) {
            XCTAssertEqual(channel, .stable)
            XCTAssertFalse(didHitNetwork)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckLatestReleaseRetriesAfterRateLimitAndSucceeds() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { request in
            attempt += 1
            let url = try XCTUnwrap(request.url)
            if attempt == 1 {
                let response = HTTPURLResponse(
                    url: url,
                    statusCode: 429,
                    httpVersion: nil,
                    headerFields: ["Retry-After": "1"]
                )!
                return (response, Data())
            }
            let payload: [String: Any] = [
                "tag_name": "2026.02.14",
                "assets": [
                    [
                        "name": "yt-dlp_macos",
                        "browser_download_url": "https://example.com/yt-dlp"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["ETag": "\"etag-v2\""]
            )!
            return (response, data)
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        let result = try await service.checkLatestRelease(channel: .stable, etag: nil)

        guard case .updateAvailable(let descriptor) = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(descriptor.version, "2026.02.14")
        XCTAssertEqual(descriptor.downloadURL.absoluteString, "https://example.com/yt-dlp")
        XCTAssertEqual(sleepRecorder.values, [1])
        XCTAssertEqual(attempt, 2)
    }

    func testCheckLatestReleaseUsesRateLimitResetHeaderDelayWhenRetryAfterMissing() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { request in
            attempt += 1
            let url = try XCTUnwrap(request.url)
            if attempt == 1 {
                let response = HTTPURLResponse(
                    url: url,
                    statusCode: 429,
                    httpVersion: nil,
                    headerFields: ["X-RateLimit-Reset": "12"]
                )!
                return (response, Data())
            }
            let payload: [String: Any] = [
                "tag_name": "2026.02.14",
                "assets": [[
                    "name": "yt-dlp_macos",
                    "browser_download_url": "https://example.com/yt-dlp"
                ]]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, data)
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        let result = try await service.checkLatestRelease(channel: .stable, etag: nil)

        guard case .updateAvailable = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(sleepRecorder.values, [12])
        XCTAssertEqual(attempt, 2)
    }

    func testCheckLatestReleaseDoesNotTreat403AsRateLimitWhenRemainingIsNonZero() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { request in
            attempt += 1
            let url = try XCTUnwrap(request.url)
            let response = HTTPURLResponse(
                url: url,
                statusCode: 403,
                httpVersion: nil,
                headerFields: ["X-RateLimit-Remaining": "10"]
            )!
            return (response, Data())
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        do {
            _ = try await service.checkLatestRelease(channel: .stable, etag: nil)
            XCTFail("Expected invalidResponse")
        } catch EngineUpdateError.invalidResponse {
            XCTAssertEqual(attempt, 1)
            XCTAssertTrue(sleepRecorder.values.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckLatestReleaseRetriesTransientServerError() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { request in
            attempt += 1
            let url = try XCTUnwrap(request.url)
            if attempt == 1 {
                let response = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!
                return (response, Data())
            }

            let payload: [String: Any] = [
                "tag_name": "nightly",
                "assets": [
                    [
                        "name": "yt-dlp_macos",
                        "browser_download_url": "https://example.com/yt-dlp-nightly"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, data)
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        let result = try await service.checkLatestRelease(channel: .nightly, etag: nil)

        guard case .updateAvailable(let descriptor) = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(descriptor.downloadURL.absoluteString, "https://example.com/yt-dlp-nightly")
        XCTAssertEqual(sleepRecorder.values, [EngineUpdateService.backoffDelay(for: 1)])
        XCTAssertEqual(attempt, 2)
    }

    func testCheckLatestReleaseRetriesTransientNetworkError() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { request in
            attempt += 1
            let url = try XCTUnwrap(request.url)
            if attempt == 1 {
                throw URLError(.timedOut)
            }
            let payload: [String: Any] = [
                "tag_name": "2026.02.14",
                "assets": [[
                    "name": "yt-dlp_macos",
                    "browser_download_url": "https://example.com/yt-dlp"
                ]]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, data)
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        let result = try await service.checkLatestRelease(channel: .stable, etag: nil)

        guard case .updateAvailable(let descriptor) = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(descriptor.version, "2026.02.14")
        XCTAssertEqual(attempt, 2)
        XCTAssertEqual(sleepRecorder.values, [EngineUpdateService.backoffDelay(for: 1)])
    }

    func testCheckLatestReleaseDoesNotRetryNonTransientNetworkError() async throws {
        var attempt = 0
        MockURLProtocol.requestHandler = { _ in
            attempt += 1
            throw URLError(.badURL)
        }

        let sleepRecorder = SleepRecorder()
        let service = try makeService(sleep: sleepRecorder.record)
        do {
            _ = try await service.checkLatestRelease(channel: .stable, etag: nil)
            XCTFail("Expected badURL")
        } catch let error as URLError {
            XCTAssertEqual(error.code, .badURL)
            XCTAssertEqual(attempt, 1)
            XCTAssertTrue(sleepRecorder.values.isEmpty)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckLatestReleaseThrowsVerificationFailureWhenVersionMissingFromManifest() async throws {
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let payload: [String: Any] = [
                "tag_name": "2026.03.01",
                "assets": [
                    [
                        "name": "yt-dlp_macos",
                        "browser_download_url": "https://example.com/yt-dlp-new"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["ETag": "\"etag-new\""]
            )!
            return (response, data)
        }

        let service = try makeService()
        do {
            _ = try await service.checkLatestRelease(channel: .stable, etag: nil)
            XCTFail("Expected verification failure")
        } catch EngineUpdateError.verificationFailed {
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckLatestReleaseReloadsManifestVerifierWhenCurrentManifestIsStale() async throws {
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let payload: [String: Any] = [
                "tag_name": "2026.03.01",
                "assets": [
                    [
                        "name": "yt-dlp_macos",
                        "browser_download_url": "https://example.com/yt-dlp-new"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, data)
        }

        let staleManifest = EngineManifest(
            generatedAt: "2026-02-10T00:00:00Z",
            channels: [EngineChannelManifest(channel: .stable, versions: [])]
        )
        let refreshedManifest = EngineManifest(
            generatedAt: "2026-03-01T00:00:00Z",
            channels: [
                EngineChannelManifest(
                    channel: .stable,
                    versions: [
                        EngineVersionRecord(
                            version: "2026.03.01",
                            url: "https://example.com/yt-dlp-new",
                            sha256: String(repeating: "a", count: 64)
                        )
                    ]
                )
            ]
        )
        let refreshedData = try JSONEncoder().encode(refreshedManifest)
        let refreshedVerifier = try EngineManifestVerifier(manifestData: refreshedData, pinnedPublicKeyBase64: nil)
        var refreshCalls = 0
        let service = try makeService(
            manifest: staleManifest,
            manifestRefresher: {
                refreshCalls += 1
                return refreshedVerifier
            }
        )

        let result = try await service.checkLatestRelease(channel: .stable, etag: nil)

        guard case .updateAvailable(let descriptor) = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(descriptor.version, "2026.03.01")
        XCTAssertEqual(descriptor.downloadURL.absoluteString, "https://example.com/yt-dlp-new")
        XCTAssertEqual(refreshCalls, 1)
    }

    func testCheckLatestReleaseThrowsVerificationFailureWhenManifestURLDoesNotMatchAsset() async throws {
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let payload: [String: Any] = [
                "tag_name": "2026.02.14",
                "assets": [
                    [
                        "name": "yt-dlp_macos",
                        "browser_download_url": "https://example.com/unexpected-url"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["ETag": "\"etag-mismatch\""]
            )!
            return (response, data)
        }

        let service = try makeService()
        do {
            _ = try await service.checkLatestRelease(channel: .stable, etag: nil)
            XCTFail("Expected verification failure")
        } catch EngineUpdateError.verificationFailed {
            XCTAssertTrue(true)
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testCheckLatestReleaseFallsBackToNonMacAssetSelectionWhenNeeded() async throws {
        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let payload: [String: Any] = [
                "tag_name": "2026.02.14",
                "assets": [
                    [
                        "name": "yt-dlp.sig",
                        "browser_download_url": "https://example.com/yt-dlp.sig"
                    ],
                    [
                        "name": "yt-dlp_2026.02.14",
                        "browser_download_url": "https://example.com/yt-dlp"
                    ]
                ]
            ]
            let data = try JSONSerialization.data(withJSONObject: payload, options: [])
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, data)
        }

        let service = try makeService()
        let result = try await service.checkLatestRelease(channel: .stable, etag: nil)

        guard case .updateAvailable(let descriptor) = result else {
            return XCTFail("Expected updateAvailable")
        }
        XCTAssertEqual(descriptor.downloadURL.absoluteString, "https://example.com/yt-dlp")
    }

    func testApplyUpdateRemovesBrokenBinaryWhenNoRollbackCandidateExists() async throws {
        let binaryData = Data("not-an-executable".utf8)
        let descriptor = EngineReleaseDescriptor(
            version: "2026.02.14",
            downloadURL: URL(string: "https://example.com/yt-dlp")!,
            etag: nil
        )
        let manifest = EngineManifest(
            generatedAt: "2026-02-14T00:00:00Z",
            channels: [
                EngineChannelManifest(
                    channel: .stable,
                    versions: [
                        EngineVersionRecord(
                            version: descriptor.version,
                            url: descriptor.downloadURL.absoluteString,
                            sha256: SHA256Hasher.hexDigest(data: binaryData)
                        )
                    ]
                )
            ]
        )

        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, binaryData)
        }

        let coordinator = EngineInstallCoordinator()
        let active = coordinator.activeBinaryURL(for: .stable)
        let previous = coordinator.previousBinaryURL(for: .stable)
        try? FileManager.default.removeItem(at: active)
        try? FileManager.default.removeItem(at: previous)

        let service = try makeService(manifest: manifest, installCoordinator: coordinator)

        do {
            _ = try await service.applyUpdate(descriptor, channel: .stable)
            XCTFail("Expected health-check failure")
        } catch EngineUpdateError.healthCheckFailed {
            XCTAssertFalse(FileManager.default.fileExists(atPath: active.path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: previous.path))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testApplyUpdateVerificationFailureDoesNotInstallBinary() async throws {
        let binaryData = Data("some-remote-binary".utf8)
        let descriptor = EngineReleaseDescriptor(
            version: "2026.02.14",
            downloadURL: URL(string: "https://example.com/yt-dlp")!,
            etag: nil
        )
        let manifest = EngineManifest(
            generatedAt: "2026-02-14T00:00:00Z",
            channels: [
                EngineChannelManifest(
                    channel: .stable,
                    versions: [
                        EngineVersionRecord(
                            version: descriptor.version,
                            url: descriptor.downloadURL.absoluteString,
                            sha256: String(repeating: "0", count: 64)
                        )
                    ]
                )
            ]
        )

        MockURLProtocol.requestHandler = { request in
            let url = try XCTUnwrap(request.url)
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (response, binaryData)
        }

        let coordinator = EngineInstallCoordinator()
        let active = coordinator.activeBinaryURL(for: .stable)
        let previous = coordinator.previousBinaryURL(for: .stable)
        try? FileManager.default.removeItem(at: active)
        try? FileManager.default.removeItem(at: previous)

        let service = try makeService(manifest: manifest, installCoordinator: coordinator)

        do {
            _ = try await service.applyUpdate(descriptor, channel: .stable)
            XCTFail("Expected verification failure")
        } catch EngineUpdateError.verificationFailed {
            XCTAssertFalse(FileManager.default.fileExists(atPath: active.path))
            XCTAssertFalse(FileManager.default.fileExists(atPath: previous.path))
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testEngineLifecycleManagerReportsUnavailableWhenUpdaterMissing() async {
        let manager = EngineLifecycleManager(engineUpdateService: nil)

        let outcome = await manager.checkForUpdate(
            channel: .stable,
            currentVersion: "managed",
            etag: nil
        )

        XCTAssertFalse(outcome.configured)
        XCTAssertEqual(outcome.status, "Engine updater unavailable")
        XCTAssertNil(manager.pendingRelease)
        XCTAssertNil(manager.pendingChannel)
    }

    func testEngineLifecycleManagerTracksPendingReleaseAfterCheck() async {
        let descriptor = EngineReleaseDescriptor(
            version: "2026.03.01",
            downloadURL: URL(string: "https://example.com/yt-dlp-new")!,
            etag: "\"etag-new\""
        )
        let updater = StubEngineUpdater(checkResult: .updateAvailable(descriptor))
        let manager = EngineLifecycleManager(engineUpdateService: updater)

        let outcome = await manager.checkForUpdate(
            channel: .stable,
            currentVersion: "managed",
            etag: nil
        )

        XCTAssertTrue(outcome.configured)
        XCTAssertEqual(outcome.status, "Engine update available (stable): 2026.03.01")
        XCTAssertEqual(manager.pendingRelease, descriptor)
        XCTAssertEqual(manager.pendingChannel, .stable)
    }

    func testEngineLifecycleManagerAppliesPendingReleaseAndClearsState() async {
        let descriptor = EngineReleaseDescriptor(
            version: "2026.03.01",
            downloadURL: URL(string: "https://example.com/yt-dlp-new")!,
            etag: "\"etag-new\""
        )
        let updater = StubEngineUpdater(
            checkResult: .updateAvailable(descriptor),
            applyResult: EngineInstallResult(binaryURL: URL(fileURLWithPath: "/tmp/yt-dlp"), previousBinaryURL: nil)
        )
        let manager = EngineLifecycleManager(engineUpdateService: updater)
        _ = await manager.checkForUpdate(channel: .stable, currentVersion: "managed", etag: nil)

        let apply = await manager.applyPendingUpdate(selectedChannel: .stable)

        XCTAssertTrue(apply.configured)
        XCTAssertEqual(apply.status, "Engine updated to 2026.03.01")
        XCTAssertEqual(apply.appliedVersion, "2026.03.01")
        XCTAssertEqual(apply.persistedChannel, .stable)
        XCTAssertEqual(apply.persistedETag, "\"etag-new\"")
        XCTAssertNil(manager.pendingRelease)
        XCTAssertNil(manager.pendingChannel)
    }

    private func makeService(
        sleep: @escaping @Sendable (TimeInterval) async -> Void = { _ in },
        manifest: EngineManifest? = nil,
        manifestRefresher: (() -> EngineManifestVerifier?)? = nil,
        installCoordinator: EngineInstallCoordinator = EngineInstallCoordinator()
    ) throws -> EngineUpdateService {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)
        let resolvedManifest = manifest ?? EngineManifest(
            generatedAt: "2026-02-14T00:00:00Z",
            channels: [
                EngineChannelManifest(
                    channel: .stable,
                    versions: [
                        EngineVersionRecord(
                            version: "2026.02.14",
                            url: "https://example.com/yt-dlp",
                            sha256: String(repeating: "0", count: 64)
                        )
                    ]
                ),
                EngineChannelManifest(
                    channel: .nightly,
                    versions: [
                        EngineVersionRecord(
                            version: "nightly",
                            url: "https://example.com/yt-dlp-nightly",
                            sha256: String(repeating: "1", count: 64)
                        )
                    ]
                )
            ]
        )
        let manifestData = try JSONEncoder().encode(resolvedManifest)
        return EngineUpdateService(
            fileManager: .default,
            urlSession: session,
            manifestVerifier: try EngineManifestVerifier(manifestData: manifestData, pinnedPublicKeyBase64: nil),
            manifestVerifierRefresher: manifestRefresher,
            installCoordinator: installCoordinator,
            nowProvider: { Date(timeIntervalSince1970: 0) },
            sleep: sleep
        )
    }

    private final class StubEngineUpdater: EngineUpdating {
        var checkResult: EngineCheckResult
        var applyResult: EngineInstallResult
        var checkError: Error?
        var applyError: Error?

        init(
            checkResult: EngineCheckResult,
            applyResult: EngineInstallResult = EngineInstallResult(
                binaryURL: URL(fileURLWithPath: "/tmp/yt-dlp"),
                previousBinaryURL: nil
            ),
            checkError: Error? = nil,
            applyError: Error? = nil
        ) {
            self.checkResult = checkResult
            self.applyResult = applyResult
            self.checkError = checkError
            self.applyError = applyError
        }

        func checkLatestRelease(channel: EngineChannel, etag: String?) async throws -> EngineCheckResult {
            if let checkError { throw checkError }
            return checkResult
        }

        func applyUpdate(_ descriptor: EngineReleaseDescriptor, channel: EngineChannel) async throws -> EngineInstallResult {
            if let applyError { throw applyError }
            return applyResult
        }
    }
}
