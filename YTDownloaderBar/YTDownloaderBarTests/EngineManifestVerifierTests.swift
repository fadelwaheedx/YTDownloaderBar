import XCTest
@testable import YT_Downloader

final class EngineManifestVerifierTests: XCTestCase {
    private func makeVerifier(entries: [EngineChannelManifest]) throws -> EngineManifestVerifier {
        let manifest = EngineManifest(generatedAt: "2026-02-14T00:00:00Z", channels: entries)
        let data = try JSONEncoder().encode(manifest)
        return try EngineManifestVerifier(manifestData: data)
    }

    func testVerifyStableChecksumPasses() throws {
        let payload = Data("fake-binary".utf8)
        let sha = SHA256Hasher.hexDigest(data: payload)

        let verifier = try makeVerifier(entries: [
            EngineChannelManifest(
                channel: .stable,
                versions: [
                    EngineVersionRecord(version: "2026.02.10", url: "https://example.com/yt-dlp", sha256: sha)
                ]
            )
        ])

        let result = try verifier.verify(
            downloadedData: payload,
            channel: .stable,
            version: "2026.02.10",
            sourceURL: URL(string: "https://example.com/yt-dlp")!
        )

        XCTAssertEqual(result.version, "2026.02.10")
        XCTAssertEqual(result.sha256, sha)
    }

    func testVerifyThrowsForChecksumMismatch() throws {
        let verifier = try makeVerifier(entries: [
            EngineChannelManifest(
                channel: .stable,
                versions: [
                    EngineVersionRecord(version: "2026.02.10", url: "https://example.com/yt-dlp", sha256: String(repeating: "0", count: 64))
                ]
            )
        ])

        XCTAssertThrowsError(
            try verifier.verify(
                downloadedData: Data("bad".utf8),
                channel: .stable,
                version: "2026.02.10",
                sourceURL: URL(string: "https://example.com/yt-dlp")!
            )
        ) { error in
            guard case EngineManifestVerifierError.checksumMismatch = error else {
                return XCTFail("Expected checksumMismatch, got \(error)")
            }
        }
    }

    func testVerifyThrowsForUnknownVersion() throws {
        let verifier = try makeVerifier(entries: [
            EngineChannelManifest(channel: .stable, versions: [])
        ])

        XCTAssertThrowsError(
            try verifier.verify(
                downloadedData: Data("whatever".utf8),
                channel: .stable,
                version: "missing",
                sourceURL: URL(string: "https://example.com/yt-dlp")!
            )
        ) { error in
            guard case EngineManifestVerifierError.manifestEntryNotFound = error else {
                return XCTFail("Expected manifestEntryNotFound, got \(error)")
            }
        }
    }
}
