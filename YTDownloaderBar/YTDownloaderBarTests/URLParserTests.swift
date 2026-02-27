import XCTest
@testable import YT_Downloader

final class URLParserTests: XCTestCase {
    func testSplit() {
        let raw = "https://www.youtube.com/watch?v=0X-b60JjHU8\nhttps://youtu.be/dQw4w9WgXcQ  https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"
        let urls = URLParser.split(raw: raw)
        XCTAssertEqual(urls, ["https://www.youtube.com/watch?v=0X-b60JjHU8", "https://youtu.be/dQw4w9WgXcQ", "https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw"])
    }

    func testSplitEmptyInput() {
        XCTAssertEqual(URLParser.split(raw: "   \n\t  "), [])
    }

    func testValidate() {
        XCTAssertTrue(URLParser.validate(["https://www.youtube.com/watch?v=0X-b60JjHU8", "http://www.youtube.com/watch?v=o62D7cX3hs4"]))
        XCTAssertFalse(URLParser.validate(["not-a-url"]))
    }

    func testValidateRejectsNonHTTPAndOptionLikeTokens() {
        XCTAssertFalse(URLParser.validate(["ftp://www.youtube.com/watch?v=0X-b60JjHU8"]))
        XCTAssertFalse(URLParser.validate(["--exec"]))
    }

    func testValidateRejectsShellMetacharacterPayloads() {
        XCTAssertFalse(URLParser.validate(["https://www.youtube.com/watch?v=0X-b60JjHU8;rm -rf /"]))
        XCTAssertFalse(URLParser.validate(["https://www.youtube.com/watch?v=$(id)"]))
        XCTAssertFalse(URLParser.validate(["https://example.com/path`whoami`"]))
    }

    func testValidateRejectsBlockedAdultURLs() {
        XCTAssertFalse(URLParser.validate(["https://www.pornhub.com/view_video.php?viewkey=abc123"]))
    }

    func testValidateRejectsExplicitAdultDomainSetAndAllowsControls() {
        let blocked = [
            "https://pornhub.com",
            "https://xvideos.com",
            "https://xnxx.com",
            "https://youporn.com",
            "https://redtube.com",
            "https://xhamster.com",
            "https://spankbang.com",
            "https://chaturbate.com",
            "https://stripchat.com",
            "https://onlyfans.com",
            "https://alphaporno.com/video/123",
            "https://example.com/nsfw/trailer"
        ]
        XCTAssertFalse(URLParser.validate(blocked))

        XCTAssertTrue(URLParser.validate([
            "https://www.youtube.com/watch?v=0X-b60JjHU8",
            "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
        ]))
    }

    func testClassifySeparatesValidAndInvalidTokens() {
        let result = URLParser.classify(["https://www.youtube.com/watch?v=o62D7cX3hs4", "notaurl", "--exec", "http://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(result.valid, ["https://www.youtube.com/watch?v=o62D7cX3hs4", "http://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(result.invalid, ["notaurl", "--exec"])
    }

    func testAnalyzeDedupesDuplicatesAndClassifiesRows() {
        let analysis = URLParser.analyze(tokens: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8",
            "https://www.youtube.com/watch?v=0X-b60JjHU8",
            "http://www.youtube.com/watch?v=o62D7cX3hs4",
            "notaurl"
        ])

        XCTAssertEqual(analysis.readyLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8", "http://www.youtube.com/watch?v=o62D7cX3hs4"])
        XCTAssertEqual(analysis.duplicateLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(analysis.invalidLinks, ["notaurl"])
        XCTAssertEqual(analysis.rows.map(\.state), [.valid, .duplicate, .valid, .invalid])
    }

    func testAnalyzeKeepsCaseSensitivePathAndQueryDistinct() {
        let analysis = URLParser.analyze(tokens: [
            "https://www.youtube.com/watch?v=AbCdEF12",
            "https://www.youtube.com/watch?v=abcdef12",
            "https://www.youtube.com/WATCH?v=AbCdEF12",
            "https://www.YOUTUBE.com/watch?v=AbCdEF12"
        ])

        XCTAssertEqual(analysis.readyLinks, [
            "https://www.youtube.com/watch?v=AbCdEF12",
            "https://www.youtube.com/watch?v=abcdef12",
            "https://www.youtube.com/WATCH?v=AbCdEF12"
        ])
        XCTAssertEqual(analysis.duplicateLinks, ["https://www.YOUTUBE.com/watch?v=AbCdEF12"])
    }

    func testAnalyzeClassifiesBlockedLinks() {
        let analysis = URLParser.analyze(tokens: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8",
            "https://www.pornhub.com/view_video.php?viewkey=abc123",
            "https://example.com/nsfw/trailer",
            "https://www.youtube.com/watch?v=0X-b60JjHU8"
        ])

        XCTAssertEqual(analysis.readyLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(analysis.blockedLinks, [
            "https://www.pornhub.com/view_video.php?viewkey=abc123",
            "https://example.com/nsfw/trailer"
        ])
        XCTAssertEqual(analysis.duplicateLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(analysis.rows.map(\.state), [.valid, .blocked, .blocked, .duplicate])
    }

    func testAnalyzeClassifiesShellPayloadsAsInvalid() {
        let analysis = URLParser.analyze(tokens: [
            "https://www.youtube.com/watch?v=0X-b60JjHU8",
            "https://www.youtube.com/watch?v=$(id)",
            "https://example.com/path;cat /etc/passwd",
            "https://example.com/path`whoami`"
        ])

        XCTAssertEqual(analysis.readyLinks, ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
        XCTAssertEqual(
            analysis.invalidLinks,
            [
                "https://www.youtube.com/watch?v=$(id)",
                "https://example.com/path;cat /etc/passwd",
                "https://example.com/path`whoami`"
            ]
        )
        XCTAssertEqual(analysis.rows.map(\.state), [.valid, .invalid, .invalid, .invalid])
    }

    func testCanonicalURLKeyStripsTrackingParams() {
        let canonical = URLParser.canonicalURLKey(
            for: "https://www.youtube.com/watch?v=0X-b60JjHU8&utm_source=telegram&si=abc123&feature=shared"
        )
        XCTAssertEqual(canonical, "https://www.youtube.com/watch?v=0X-b60JjHU8")
    }

    func testCanonicalURLKeyKeepsVideoAndPlaylistIdentifiers() {
        let canonical = URLParser.canonicalURLKey(
            for: "https://www.youtube.com/watch?list=PL123&v=abcDEF12&utm_campaign=test"
        )
        XCTAssertEqual(canonical, "https://www.youtube.com/watch?list=PL123&v=abcDEF12")
    }
}
