import XCTest
@testable import YT_Downloader

final class DependencyUpdateServiceTests: XCTestCase {
    private struct StubManagedDependencyService: ManagedDependencyServicing {
        let installReport: ManagedDependencyOperationReport
        let updateReport: ManagedDependencyOperationReport

        func installMissing(channel: EngineChannel) -> ManagedDependencyOperationReport {
            installReport
        }

        func updateAll(channel: EngineChannel) -> ManagedDependencyOperationReport {
            updateReport
        }
    }

    private func makeReport(mode: ManagedDependencyOperationMode) -> ManagedDependencyOperationReport {
        ManagedDependencyOperationReport(
            mode: mode,
            results: [
                ManagedDependencyResult(
                    dependency: .ytDlp,
                    status: .installed,
                    destinationURL: URL(fileURLWithPath: "/tmp/yt-dlp")
                )
            ]
        )
    }

    func testPerformFailsWhenQueueIsActive() {
        let service = DependencyUpdateService(
            managedDependencyService: StubManagedDependencyService(
                installReport: makeReport(mode: .missingOnly),
                updateReport: makeReport(mode: .updateAll)
            )
        )

        XCTAssertThrowsError(
            try service.perform(mode: .installMissing, channel: .stable, queueIsIdle: false)
        ) { error in
            XCTAssertEqual(error as? DependencyUpdateError, .blockedWhileQueueActive)
        }
    }

    func testPerformReturnsUnderlyingReport() throws {
        let expected = makeReport(mode: .updateAll)
        let service = DependencyUpdateService(
            managedDependencyService: StubManagedDependencyService(
                installReport: makeReport(mode: .missingOnly),
                updateReport: expected
            )
        )

        let actual = try service.perform(mode: .updateAll, channel: .stable, queueIsIdle: true)
        XCTAssertEqual(actual, expected)
    }
}
