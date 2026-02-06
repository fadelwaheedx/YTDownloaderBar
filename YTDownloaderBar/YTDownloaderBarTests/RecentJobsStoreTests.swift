import XCTest
@testable import YT_Downloader

final class RecentJobsStoreTests: XCTestCase {
    func testAppendAndLoad() {
        let store = RecentJobsStore(maxItems: 2)
        let job1 = DownloadJob(urls: ["https://a.com"])
        let job2 = DownloadJob(urls: ["https://b.com"])
        store.append(job1)
        store.append(job2)
        let items = store.load()
        XCTAssertGreaterThanOrEqual(items.count, 2)
    }

    func testMaxItemsEnforced() {
        let store = RecentJobsStore(maxItems: 2)
        store.append(DownloadJob(urls: ["https://1.com"]))
        store.append(DownloadJob(urls: ["https://2.com"]))
        store.append(DownloadJob(urls: ["https://3.com"]))
        let items = store.load()
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].urls.first, "https://3.com")
    }
}
