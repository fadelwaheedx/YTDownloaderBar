import Foundation
import CryptoKit

enum SHA256Hasher {
    static func hexDigest(data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
