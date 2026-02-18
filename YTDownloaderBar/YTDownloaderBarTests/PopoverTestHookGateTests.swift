import XCTest
@testable import YT_Downloader

final class PopoverTestHookGateTests: XCTestCase {
    func testAllowsHelperWhenUITestAndPopoverArgumentsArePresentAndBuildAllowsHooks() {
        let shouldExpose = PopoverTestHookGate.shouldExposeWorkflowStepHelper(
            arguments: ["--uitest", "--uitest-open-popover"],
            buildAllowsUITestHooks: true
        )

        XCTAssertTrue(shouldExpose)
    }

    func testBlocksHelperWhenBuildDisablesHooks() {
        let shouldExpose = PopoverTestHookGate.shouldExposeWorkflowStepHelper(
            arguments: ["--uitest", "--uitest-open-popover"],
            buildAllowsUITestHooks: false
        )

        XCTAssertFalse(shouldExpose)
    }

    func testBlocksHelperWhenPopoverArgumentMissing() {
        let shouldExpose = PopoverTestHookGate.shouldExposeWorkflowStepHelper(
            arguments: ["--uitest"],
            buildAllowsUITestHooks: true
        )

        XCTAssertFalse(shouldExpose)
    }

    func testBlocksHelperWhenUITestArgumentMissing() {
        let shouldExpose = PopoverTestHookGate.shouldExposeWorkflowStepHelper(
            arguments: ["--uitest-open-popover"],
            buildAllowsUITestHooks: true
        )

        XCTAssertFalse(shouldExpose)
    }
}
