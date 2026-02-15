import XCTest
@testable import YT_Downloader

final class WorkflowTimelineMapperTests: XCTestCase {
    func testMapsTerminalErrorAndCanceledToDoneStep() {
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .error), 3)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .canceled), 3)
    }

    func testMapsActivePhasesInOrder() {
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .idle), 0)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .preparing), 0)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .downloading), 1)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .postProcessing), 2)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .canceling), 2)
        XCTAssertEqual(WorkflowTimelineMapper.index(for: .success), 3)
    }
}
