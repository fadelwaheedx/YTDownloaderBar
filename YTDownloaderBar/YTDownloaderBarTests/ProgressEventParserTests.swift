import XCTest
@testable import YT_Downloader

final class ProgressEventParserTests: XCTestCase {
    func testParsesDownloadProgressJSONLine() {
        let parser = ProgressEventParser()

        let events = parser.append(chunk: "download:{\"_percent_str\":\" 10.0%\",\"speed\":\"1.00MiB/s\",\"eta\":\"00:10\"}\n")

        XCTAssertEqual(events.count, 1)
        guard case .download(let payload) = events[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 10.0)
        XCTAssertEqual(payload.speed, "1.00MiB/s")
        XCTAssertEqual(payload.eta, "00:10")
    }

    func testHandlesPartialChunks() {
        let parser = ProgressEventParser()

        let first = parser.append(chunk: "download:{\"_percent_str\":\" 2")
        XCTAssertTrue(first.isEmpty)

        let second = parser.append(chunk: "5.0%\",\"speed\":\"2MiB/s\",\"eta\":\"00:03\"}\n")
        XCTAssertEqual(second.count, 1)
        guard case .download(let payload) = second[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 25.0)
    }

    func testParsesFFmpegProgressEvent() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "ffmpeg:frame=120 out_time_ms=5000000 speed=1.4x progress=continue\n")

        XCTAssertEqual(events.count, 1)
        guard case .postProcess(let payload) = events[0] else {
            return XCTFail("Expected post process payload")
        }
        XCTAssertEqual(payload.frame, "120")
        XCTAssertEqual(payload.outTimeMS, "5000000")
        XCTAssertEqual(payload.speed, "1.4x")
    }

    func testParsesDownloadProgressKeyValueTemplateLine() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "download:dl=123:tot=456:eta=7:spd=1024:pc=12.5%\n")

        XCTAssertEqual(events.count, 1)
        guard case .download(let payload) = events[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 12.5)
        XCTAssertEqual(payload.speed, "1024")
        XCTAssertEqual(payload.eta, "7")
    }

    func testParsesDownloadProgressKeyValueLineWhenTotalBytesAreUnknown() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "download:dl=1048576:tot=unknown:eta=--:spd=2.5MiB/s:pc=25.0%\n")

        XCTAssertEqual(events.count, 1)
        guard case .download(let payload) = events[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 25.0)
        XCTAssertEqual(payload.speed, "2.5MiB/s")
        XCTAssertEqual(payload.eta, "--")
    }

    func testParsesDownloadProgressJSONWithUnavailablePercentWithoutDroppingEvent() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "download:{\"_percent_str\":\"N/A\",\"speed\":\"1.50MiB/s\",\"eta\":\"--\"}\n")

        XCTAssertEqual(events.count, 1)
        guard case .download(let payload) = events[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertNil(payload.percent)
        XCTAssertEqual(payload.speed, "1.50MiB/s")
        XCTAssertEqual(payload.eta, "--")
    }

    func testParsesBracketedFFmpegProgressLineWithoutExplicitPrefix() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "[ffmpeg] out_time_ms=5000000\n")

        XCTAssertEqual(events.count, 1)
        guard case .postProcess(let payload) = events[0] else {
            return XCTFail("Expected post process payload")
        }
        XCTAssertEqual(payload.outTimeMS, "5000000")
    }

    func testParsesBareFFmpegProgressKeyValueLine() {
        let parser = ProgressEventParser()
        let events = parser.append(chunk: "progress=end\n")

        XCTAssertEqual(events.count, 1)
        guard case .postProcess(let payload) = events[0] else {
            return XCTFail("Expected post process payload")
        }
        XCTAssertEqual(payload.progress, "end")
    }

    func testFlushRemainingParsesTrailingEventWithoutDelimiter() {
        let parser = ProgressEventParser()
        XCTAssertTrue(parser.append(chunk: "download:dl=1:tot=2:eta=3:spd=4:pc=50%").isEmpty)

        let flushed = parser.flushRemaining()
        XCTAssertEqual(flushed.count, 1)
        guard case .download(let payload) = flushed[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 50)
    }

    func testFlushRemainingClearsParserBuffer() {
        let parser = ProgressEventParser()
        _ = parser.append(chunk: "meta:hello")
        XCTAssertEqual(parser.flushRemaining().count, 1)
        XCTAssertTrue(parser.flushRemaining().isEmpty)
    }

    func testAppendDataParsesUTF8AcrossChunkBoundaries() {
        let parser = ProgressEventParser()
        let line = "meta:مرحبا\n"
        let bytes = Array(line.utf8)
        let split = max(1, bytes.count - 3)
        let first = Data(bytes[0..<split])
        let second = Data(bytes[split..<bytes.count])

        XCTAssertTrue(parser.append(data: first).isEmpty)
        let events = parser.append(data: second)
        XCTAssertEqual(events.count, 1)
        guard case .metadata(let value) = events[0] else {
            return XCTFail("Expected metadata payload")
        }
        XCTAssertEqual(value, "meta:مرحبا")
    }

    func testAppendDataSkipsInvalidUTF8UntilDelimiter() {
        let parser = ProgressEventParser()
        let invalid = Data([0xC3]) // Truncated UTF-8 sequence
        XCTAssertTrue(parser.append(data: invalid).isEmpty)

        let events = parser.append(data: Data("download:dl=1:tot=2:eta=3:spd=4:pc=50%\n".utf8))
        XCTAssertEqual(events.count, 1)
        guard case .download(let payload) = events[0] else {
            return XCTFail("Expected download payload")
        }
        XCTAssertEqual(payload.percent, 50)
    }
    
    func testParserPerformanceWithHighVolume() {
        let parser = ProgressEventParser()
        // Create a large chunk of data simulating rapid log output
        let line = "download:{\"_percent_str\":\" 10.0%\",\"speed\":\"1.00MiB/s\",\"eta\":\"00:10\"}\n"
        // 10,000 lines ~ 700KB
        let data = Data(String(repeating: line, count: 10000).utf8)
        
        measure {
            let events = parser.append(data: data)
            XCTAssertEqual(events.count, 10000)
        }
    }
}
