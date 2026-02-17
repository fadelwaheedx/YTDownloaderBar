import Foundation
import CryptoKit

struct EngineManifest: Codable {
    var generatedAt: String?
    var channels: [EngineChannelManifest]
}

struct EngineSignedManifestEnvelope: Codable {
    var payload: EngineManifest
    var signature: String
}

struct EngineChannelManifest: Codable {
    var channel: EngineChannel
    var versions: [EngineVersionRecord]
}

struct EngineVersionRecord: Codable, Equatable {
    var version: String
    var url: String
    var sha256: String
}

enum EngineManifestVerifierError: Error, Equatable {
    case invalidManifest
    case unsignedManifest
    case invalidPublicKey
    case invalidSignatureEncoding
    case invalidSignature
    case manifestEntryNotFound
    case checksumMismatch
    case urlMismatch
}

final class EngineManifestVerifier {
    static let bundledPublicKeyBase64 = "y4CcGbKm/vsJwZjMzftGe7fGhObQ8uls/L+9dKw7lCA="

    private let manifest: EngineManifest
    let generatedAtDate: Date?

    init(
        manifestData: Data,
        pinnedPublicKeyBase64: String? = EngineManifestVerifier.bundledPublicKeyBase64
    ) throws {
        if let pinnedPublicKeyBase64, !pinnedPublicKeyBase64.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.manifest = try Self.decodeSignedManifest(
                manifestData: manifestData,
                pinnedPublicKeyBase64: pinnedPublicKeyBase64
            )
            self.generatedAtDate = Self.parseGeneratedAt(self.manifest.generatedAt)
            return
        }

        let decoder = JSONDecoder()
        guard let decoded = try? decoder.decode(EngineManifest.self, from: manifestData) else {
            throw EngineManifestVerifierError.invalidManifest
        }
        self.manifest = decoded
        self.generatedAtDate = Self.parseGeneratedAt(decoded.generatedAt)
    }

    func versionRecord(channel: EngineChannel, version: String) -> EngineVersionRecord? {
        manifest.channels
            .first(where: { $0.channel == channel })?
            .versions
            .first(where: { $0.version == version })
    }

    func hasConfiguredVersions(for channel: EngineChannel) -> Bool {
        guard let channelManifest = manifest.channels.first(where: { $0.channel == channel }) else {
            return false
        }
        return !channelManifest.versions.isEmpty
    }

    @discardableResult
    func verify(
        downloadedData: Data,
        channel: EngineChannel,
        version: String,
        sourceURL: URL
    ) throws -> EngineVersionRecord {
        guard let record = versionRecord(channel: channel, version: version) else {
            throw EngineManifestVerifierError.manifestEntryNotFound
        }
        if record.url != sourceURL.absoluteString {
            throw EngineManifestVerifierError.urlMismatch
        }
        let actual = SHA256Hasher.hexDigest(data: downloadedData).lowercased()
        if actual != record.sha256.lowercased() {
            throw EngineManifestVerifierError.checksumMismatch
        }
        return record
    }

    private static func decodeSignedManifest(
        manifestData: Data,
        pinnedPublicKeyBase64: String
    ) throws -> EngineManifest {
        let decoder = JSONDecoder()
        guard let envelope = try? decoder.decode(EngineSignedManifestEnvelope.self, from: manifestData) else {
            if (try? decoder.decode(EngineManifest.self, from: manifestData)) != nil {
                throw EngineManifestVerifierError.unsignedManifest
            }
            throw EngineManifestVerifierError.invalidManifest
        }

        guard let publicKeyData = Data(base64Encoded: pinnedPublicKeyBase64) else {
            throw EngineManifestVerifierError.invalidPublicKey
        }
        guard let signatureData = Data(base64Encoded: envelope.signature) else {
            throw EngineManifestVerifierError.invalidSignatureEncoding
        }
        let publicKey: Curve25519.Signing.PublicKey
        do {
            publicKey = try Curve25519.Signing.PublicKey(rawRepresentation: publicKeyData)
        } catch {
            throw EngineManifestVerifierError.invalidPublicKey
        }
        let payloadData = try canonicalPayloadData(for: envelope.payload)
        guard publicKey.isValidSignature(signatureData, for: payloadData) else {
            throw EngineManifestVerifierError.invalidSignature
        }
        return envelope.payload
    }

    static func canonicalPayloadData(for manifest: EngineManifest) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return try encoder.encode(manifest)
    }

    private static func parseGeneratedAt(_ generatedAt: String?) -> Date? {
        guard let generatedAt, !generatedAt.isEmpty else { return nil }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let parsed = formatter.date(from: generatedAt) {
            return parsed
        }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: generatedAt)
    }
}
