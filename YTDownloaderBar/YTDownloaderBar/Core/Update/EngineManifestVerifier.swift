import Foundation

struct EngineManifest: Codable {
    var generatedAt: String?
    var channels: [EngineChannelManifest]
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
    case manifestEntryNotFound
    case checksumMismatch
    case urlMismatch
}

final class EngineManifestVerifier {
    private let manifest: EngineManifest

    init(manifestData: Data) throws {
        let decoder = JSONDecoder()
        do {
            self.manifest = try decoder.decode(EngineManifest.self, from: manifestData)
        } catch {
            throw EngineManifestVerifierError.invalidManifest
        }
    }

    func versionRecord(channel: EngineChannel, version: String) -> EngineVersionRecord? {
        manifest.channels
            .first(where: { $0.channel == channel })?
            .versions
            .first(where: { $0.version == version })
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
}
