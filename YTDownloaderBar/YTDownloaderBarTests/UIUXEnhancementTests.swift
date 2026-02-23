import XCTest
@testable import YT_Downloader

final class UIUXEnhancementTests: XCTestCase {
    
    // MARK: - ABTestingService Tests
    
    func testABTestingServiceFlags() {
        let service = ABTestingService.shared
        service.setFlags(["minimalist_input": "true", "experimental_history_ui": "false"])
        
        XCTAssertTrue(service.isEnabled(.minimalistInput))
        XCTAssertFalse(service.isEnabled(.experimentalHistoryUI))
        XCTAssertEqual(service.value(for: "minimalist_input"), "true")
    }
    
    // MARK: - DownloadHistoryStore Pagination Tests
    
    func testHistoryPagination() {
        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("test-history.json")
        let store = DownloadHistoryStore(maxItems: 100, fileURL: tempURL)
        store.clear()
        
        // Populate with 15 items
        for i in 0..<15 {
            let entry = DownloadHistoryEntry(
                id: UUID(),
                createdAt: Date(),
                finishedAt: Date(),
                sourceURL: "https://example.com/\(i)",
                outputFolder: "/tmp",
                finalFilePath: nil,
                lifecycleState: .completed,
                errorMessage: nil,
                commandSummary: nil,
                durationSeconds: nil,
                fileSizeBytes: nil
            )
            store.append(entry)
        }
        
        // Test pages of size 5
        let page0 = store.loadPage(page: 0, pageSize: 5)
        XCTAssertEqual(page0.count, 5)
        XCTAssertEqual(page0.first?.sourceURL, "https://example.com/14") // Newest first
        
        let page1 = store.loadPage(page: 1, pageSize: 5)
        XCTAssertEqual(page1.count, 5)
        
        let page2 = store.loadPage(page: 2, pageSize: 5)
        XCTAssertEqual(page2.count, 5)
        
        let page3 = store.loadPage(page: 3, pageSize: 5)
        XCTAssertEqual(page3.count, 0)
        
        try? FileManager.default.removeItem(at: tempURL)
    }
}
