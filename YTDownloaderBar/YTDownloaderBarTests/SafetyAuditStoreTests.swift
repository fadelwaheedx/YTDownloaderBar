import XCTest
@testable import YT_Downloader

final class SafetyAuditStoreTests: XCTestCase {
    func testAppendAndRecentRespectMaxEntries() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("SafetyAuditStoreTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = directory.appendingPathComponent("audit.json")
        let store = SafetyAuditStore(fileURL: fileURL, maxEntries: 3)

        for idx in 1...5 {
            store.append(
                SafetyAuditEvent(
                    timestamp: Date(timeIntervalSince1970: TimeInterval(idx)),
                    mode: .balanced,
                    decision: .block,
                    reasonCode: .explicitKeywordMatch,
                    domain: "example.com",
                    extractorKey: nil,
                    overrideUsed: false,
                    note: "event-\(idx)"
                )
            )
        }

        let recent = store.recent(limit: 10)
        XCTAssertEqual(recent.count, 3)
        XCTAssertEqual(recent.map(\.note), ["event-3", "event-4", "event-5"])
    }
}
