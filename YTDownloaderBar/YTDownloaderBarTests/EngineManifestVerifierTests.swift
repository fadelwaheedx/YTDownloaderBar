import XCTest
import CryptoKit
@testable import YT_Downloader

final class EngineManifestVerifierTests: XCTestCase {
    private func makeManifest(entries: [EngineChannelManifest]) -> EngineManifest {
        EngineManifest(generatedAt: "2026-02-14T00:00:00Z", channels: entries)
    }

    private func makeSignedManifestData(
        manifest: EngineManifest,
        privateKey: Curve25519.Signing.PrivateKey
    ) throws -> Data {
        let payloadData = try EngineManifestVerifier.canonicalPayloadData(for: manifest)
        let signature = try privateKey.signature(for: payloadData).base64EncodedString()
        let envelope = EngineSignedManifestEnvelope(payload: manifest, signature: signature)
        return try JSONEncoder().encode(envelope)
    }

    func testVerifySignedManifestPassesWithPinnedPublicKey() throws {
        let payload = Data("fake-binary".utf8)
        let sha = SHA256Hasher.hexDigest(data: payload)
        let manifest = makeManifest(entries: [
            EngineChannelManifest(
                channel: .stable,
                versions: [
                    EngineVersionRecord(version: "2026.02.10", url: "https://example.com/yt-dlp", sha256: sha)
                ]
            )
        ])
        let privateKey = Curve25519.Signing.PrivateKey()
        let manifestData = try makeSignedManifestData(manifest: manifest, privateKey: privateKey)
        let verifier = try EngineManifestVerifier(
            manifestData: manifestData,
            pinnedPublicKeyBase64: privateKey.publicKey.rawRepresentation.base64EncodedString()
        )

        let result = try verifier.verify(
            downloadedData: payload,
            channel: .stable,
            version: "2026.02.10",
            sourceURL: URL(string: "https://example.com/yt-dlp")!
        )

        XCTAssertEqual(result.version, "2026.02.10")
        XCTAssertEqual(result.sha256, sha)
    }

    func testUnsignedManifestRejectedWhenPinnedPublicKeyIsRequired() throws {
        let manifest = makeManifest(entries: [EngineChannelManifest(channel: .stable, versions: [])])
        let data = try JSONEncoder().encode(manifest)
        let key = Curve25519.Signing.PrivateKey()

        XCTAssertThrowsError(
            try EngineManifestVerifier(
                manifestData: data,
                pinnedPublicKeyBase64: key.publicKey.rawRepresentation.base64EncodedString()
            )
        ) { error in
            XCTAssertEqual(error as? EngineManifestVerifierError, .unsignedManifest)
        }
    }

    func testVerifyThrowsForInvalidSignature() throws {
        let payload = Data("fake-binary".utf8)
        let sha = SHA256Hasher.hexDigest(data: payload)
        let manifest = makeManifest(entries: [
            EngineChannelManifest(
                channel: .stable,
                versions: [
                    EngineVersionRecord(version: "2026.02.10", url: "https://example.com/yt-dlp", sha256: sha)
                ]
            )
        ])
        let keyA = Curve25519.Signing.PrivateKey()
        let keyB = Curve25519.Signing.PrivateKey()
        let manifestData = try makeSignedManifestData(manifest: manifest, privateKey: keyA)

        XCTAssertThrowsError(
            try EngineManifestVerifier(
                manifestData: manifestData,
                pinnedPublicKeyBase64: keyB.publicKey.rawRepresentation.base64EncodedString()
            )
        ) { error in
            XCTAssertEqual(error as? EngineManifestVerifierError, .invalidSignature)
        }
    }

    func testVerifyThrowsForChecksumMismatch() throws {
        let manifest = makeManifest(entries: [
            EngineChannelManifest(
                channel: .stable,
                versions: [
                    EngineVersionRecord(version: "2026.02.10", url: "https://example.com/yt-dlp", sha256: String(repeating: "0", count: 64))
                ]
            )
        ])
        let verifier = try EngineManifestVerifier(
            manifestData: try JSONEncoder().encode(manifest),
            pinnedPublicKeyBase64: nil
        )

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
}
