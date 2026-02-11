import XCTest
@testable import YT_Downloader

final class RecentJobsStoreTests: XCTestCase {
    func testAppendAndLoad() {
        let store = RecentJobsStore(maxItems: 2)
        let job1 = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        let job2 = DownloadJob(urls: ["https://www.youtube.com/watch?v=o62D7cX3hs4"])
        store.append(job1)
        store.append(job2)
        let items = store.load()
        XCTAssertGreaterThanOrEqual(items.count, 2)
    }

    func testMaxItemsEnforced() {
        let store = RecentJobsStore(maxItems: 2)
        store.append(DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"]))
        store.append(DownloadJob(urls: ["https://www.youtube.com/watch?v=o62D7cX3hs4"]))
        store.append(DownloadJob(urls: ["https://www.youtube.com/watch?v=dQw4w9WgXcQ"]))
        let items = store.load()
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].urls.first, "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
    }

    func testHidePersonalInformationRedactsPersistedRecentJobs() {
        let store = RecentJobsStore(maxItems: 2)
        var job = DownloadJob(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8&private_token=abc123"])
        job.hidePersonalInformation = true
        job.outputFolder = "/Users/fadelwaheed/Downloads/Private"
        job.cookiesFilePath = "/Users/fadelwaheed/secret-cookies.txt"

        store.append(job)

        let items = store.load()
        guard let saved = items.first(where: { $0.id == job.id }) else {
            XCTFail("Expected saved job")
            return
        }
        XCTAssertEqual(saved.urls, ["<redacted>"])
        XCTAssertEqual(saved.outputFolder, "<redacted>")
        XCTAssertNil(saved.cookiesFilePath)
    }
}
