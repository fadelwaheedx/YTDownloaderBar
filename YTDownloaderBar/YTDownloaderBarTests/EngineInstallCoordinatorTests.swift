import XCTest
@testable import YT_Downloader

final class EngineInstallCoordinatorTests: XCTestCase {
    private func makeTempDirectory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("engine-install-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func makeExecutableScript(contents: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("engine-health-\(UUID().uuidString).sh")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url
    }

    func testHealthCheckFallsBackToLocalCapabilityProbeWhenSmokeURLFails() throws {
        let script = try makeExecutableScript(contents: """
        #!/bin/sh
        if [ "$1" = "--version" ]; then
          echo "2026.02.14"
          exit 0
        fi
        if [ "$1" = "--simulate" ]; then
          exit 1
        fi
        if [ "$1" = "--list-extractors" ]; then
          exit 0
        fi
        exit 1
        """)

        let coordinator = EngineInstallCoordinator()
        let passed = coordinator.performHealthCheck(binaryURL: script, smokeURL: URL(string: "https://example.com")!)

        XCTAssertTrue(passed)
    }

    func testHealthCheckFailsWhenVersionProbeFails() throws {
        let script = try makeExecutableScript(contents: """
        #!/bin/sh
        if [ "$1" = "--version" ]; then
          exit 2
        fi
        exit 0
        """)

        let coordinator = EngineInstallCoordinator()
        let passed = coordinator.performHealthCheck(binaryURL: script, smokeURL: URL(string: "https://example.com")!)

        XCTAssertFalse(passed)
    }

    func testManagedEnginePathUsesToolsDirectoryContract() throws {
        let appSupport = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: appSupport) }

        let coordinator = EngineInstallCoordinator(
            appSupportURL: appSupport,
            removeQuarantineAttribute: { _ in true }
        )

        let active = coordinator.activeBinaryURL(for: .stable)
        let previous = coordinator.previousBinaryURL(for: .nightly)

        XCTAssertTrue(active.path.hasSuffix("/tools/yt-dlp/yt-dlp"), active.path)
        XCTAssertTrue(previous.path.hasSuffix("/tools/yt-dlp/yt-dlp.prev"), previous.path)
    }

    func testInstallFailsClosedWhenQuarantineRemovalFails() throws {
        let appSupport = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: appSupport) }

        let coordinator = EngineInstallCoordinator(
            appSupportURL: appSupport,
            removeQuarantineAttribute: { _ in false }
        )

        do {
            _ = try coordinator.install(downloadedBinaryData: Data("#!/bin/sh\necho 1\n".utf8), channel: .stable)
            XCTFail("Expected quarantine-removal failure")
        } catch let error as EngineInstallError {
            guard case .quarantineRemovalFailed = error else {
                XCTFail("Expected quarantineRemovalFailed, got \(error)")
                return
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testInstallPromotesBinaryAndPreservesRollbackCopy() throws {
        let appSupport = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: appSupport) }

        var quarantineCalls: [URL] = []
        let coordinator = EngineInstallCoordinator(
            appSupportURL: appSupport,
            removeQuarantineAttribute: { url in
                quarantineCalls.append(url)
                return true
            }
        )

        let first = Data("#!/bin/sh\necho first\n".utf8)
        let second = Data("#!/bin/sh\necho second\n".utf8)
        let firstResult = try coordinator.install(downloadedBinaryData: first, channel: .stable)
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: firstResult.binaryURL.path))

        let secondResult = try coordinator.install(downloadedBinaryData: second, channel: .stable)
        let active = coordinator.activeBinaryURL(for: .stable)
        let previous = coordinator.previousBinaryURL(for: .stable)

        XCTAssertEqual(secondResult.binaryURL, active)
        XCTAssertTrue(FileManager.default.fileExists(atPath: previous.path))
        XCTAssertEqual(try Data(contentsOf: active), second)
        XCTAssertEqual(try Data(contentsOf: previous), first)
        XCTAssertGreaterThanOrEqual(quarantineCalls.count, 2)
    }

    func testRollbackThrowsWhenPreviousBinaryMissing() throws {
        let appSupport = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: appSupport) }

        let coordinator = EngineInstallCoordinator(
            appSupportURL: appSupport,
            removeQuarantineAttribute: { _ in true }
        )

        XCTAssertThrowsError(try coordinator.rollback(channel: .stable)) { error in
            guard case EngineInstallError.rollbackUnavailable = error else {
                return XCTFail("Expected rollbackUnavailable, got \(error)")
            }
        }
    }

    func testRollbackPromotesPreviousBinaryToActive() throws {
        let appSupport = try makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: appSupport) }

        let coordinator = EngineInstallCoordinator(
            appSupportURL: appSupport,
            removeQuarantineAttribute: { _ in true }
        )
        let active = coordinator.activeBinaryURL(for: .stable)
        let previous = coordinator.previousBinaryURL(for: .stable)
        try FileManager.default.createDirectory(at: active.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("active".utf8).write(to: active)
        try Data("previous".utf8).write(to: previous)

        try coordinator.rollback(channel: .stable)

        XCTAssertEqual(try String(contentsOf: active), "previous")
        XCTAssertFalse(FileManager.default.fileExists(atPath: previous.path))
    }

    func testHealthCheckFailsWhenVersionProbeTimesOut() throws {
        let script = try makeExecutableScript(contents: """
        #!/bin/sh
        if [ "$1" = "--version" ]; then
          sleep 10
          exit 0
        fi
        exit 0
        """)

        let coordinator = EngineInstallCoordinator()
        let passed = coordinator.performHealthCheck(binaryURL: script, smokeURL: URL(string: "https://example.com")!)

        XCTAssertFalse(passed)
    }
}
