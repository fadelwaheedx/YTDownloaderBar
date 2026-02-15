import XCTest
@testable import YT_Downloader

final class EngineInstallCoordinatorTests: XCTestCase {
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
}
