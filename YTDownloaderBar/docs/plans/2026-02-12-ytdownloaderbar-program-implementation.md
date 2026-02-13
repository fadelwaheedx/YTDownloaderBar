# YTDownloaderBar Improvement Program Implementation Plan

> **For Codex:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Replace release-blocking private-auth dependency and deliver architecture, UX, and AppIntents improvements in the approved order (`Architecture -> UX -> AppIntents`) with deterministic release evidence.

**Architecture:** Introduce an interaction-event boundary so `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift` emits typed UI intents instead of directly presenting alerts/open actions. Then consume unified runtime contracts in popover/settings surfaces for required-vs-optional tooling and queue visibility. Finally align `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/AppIntents/DownloaderIntents.swift` with the same command/state path used by UI flows.

**Tech Stack:** Swift 5, SwiftUI, AppKit, XCTest/XCUITest, XcodeGen, shell scripts (`make test-release`, `xcodebuild`)

---

### Task 1: Replace `S72` With Deterministic Auth Scenario

**Skill refs:** `@test-driven-development`, `@verification-before-completion`

**Files:**
- Create: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/scripts/check_s72_gate.sh`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/REAL_DATA_80_SCENARIOS.md`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/SCENARIO_EXECUTION_MATRIX.md`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/scenario-results.csv`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/test-run-report.md`

**Step 1: Write the failing check**

```bash
#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if rg -n '^"S72".*"blocked","blocked"' "$ROOT_DIR/docs/scenario-results.csv" >/dev/null; then
  echo "FAIL: S72 is still blocked in scenario-results.csv"
  exit 1
fi
if rg -n 'Release Decision|`block`|S72.*blocked' "$ROOT_DIR/docs/test-run-report.md" >/dev/null; then
  echo "FAIL: test-run-report still indicates blocked release due to S72"
  exit 1
fi
echo "PASS: S72 gating block removed"
```

**Step 2: Run check to verify it fails**

Run: `bash scripts/check_s72_gate.sh`  
Expected: FAIL lines indicating blocked `S72`.

**Step 3: Implement deterministic auth scenario replacement**

- Replace `S72` description to an auth flow that is reproducible without private-account credentials (for example: invalid/expired cookies file handling and remediation behavior).
- Update matrix/report/csv rows so `S72` is no longer `blocked` and report gate no longer says release is blocked by unavailable credentials.

**Step 4: Run check to verify it passes**

Run: `bash scripts/check_s72_gate.sh`  
Expected: `PASS: S72 gating block removed`.

**Step 5: Commit**

```bash
git add scripts/check_s72_gate.sh REAL_DATA_80_SCENARIOS.md SCENARIO_EXECUTION_MATRIX.md docs/scenario-results.csv docs/test-run-report.md
git commit -m "test: replace blocked S72 with deterministic auth gate"
```

### Task 2: Add App Interaction Event Boundary

**Skill refs:** `@test-driven-development`, `@systematic-debugging`

**Files:**
- Create: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppInteractionEvent.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppViewModelInteractionEventTests.swift`

**Step 1: Write the failing tests**

```swift
func testMissingToolEmitsOpenOnboardingEvent() {
    let vm = makeViewModelWithMissingYTDlp()
    vm.startDownload(urls: ["https://www.youtube.com/watch?v=0X-b60JjHU8"])
    XCTAssertEqual(vm.pendingInteractionEvent, .openOnboarding)
}

func testInvalidURLMixEmitsDecisionEvent() {
    let vm = makeViewModelWithToolsPresent()
    vm.startDownload(urls: ["notaurl", "https://www.youtube.com/watch?v=0X-b60JjHU8"])
    XCTAssertEqual(vm.pendingInteractionEvent, .confirmInvalidURLs)
}
```

**Step 2: Run tests to verify failure**

Run:  
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests/AppViewModelInteractionEventTests`  
Expected: FAIL due to missing `pendingInteractionEvent` and event types.

**Step 3: Write minimal implementation**

```swift
enum AppInteractionEvent: Equatable {
    case openOnboarding
    case confirmInvalidURLs
    case showMissingDependency(message: String)
    case openExternalURL(URL)
}

@Published var pendingInteractionEvent: AppInteractionEvent?
```

- Update `startDownload(urls:)` and related branches to emit `pendingInteractionEvent` instead of directly presenting side effects in first pass.

**Step 4: Run tests to verify pass**

Run same `xcodebuild` command.  
Expected: PASS for the new test class.

**Step 5: Commit**

```bash
git add YTDownloaderBar/ViewModels/AppInteractionEvent.swift YTDownloaderBar/ViewModels/AppViewModel.swift YTDownloaderBarTests/AppViewModelInteractionEventTests.swift
git commit -m "refactor: emit interaction events from AppViewModel"
```

### Task 3: Move Alert/External Action Presentation to UI Layer

**Skill refs:** `@test-driven-development`, `@macos-best-practices`

**Files:**
- Create: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/AppInteractionPresenter.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/StatusBarController.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/PanelView.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppInteractionPresenterTests.swift`

**Step 1: Write the failing presenter tests**

```swift
func testOpenOnboardingEventInvokesOnboardingHandler() {
    let presenter = AppInteractionPresenter()
    var didOpen = false
    presenter.handle(.openOnboarding, openOnboarding: { didOpen = true }, openURL: { _ in }, showAlert: { _ in })
    XCTAssertTrue(didOpen)
}
```

**Step 2: Run tests to verify failure**

Run:  
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests/AppInteractionPresenterTests`  
Expected: FAIL (presenter missing).

**Step 3: Write minimal implementation**

```swift
struct AppInteractionPresenter {
    func handle(
        _ event: AppInteractionEvent,
        openOnboarding: () -> Void,
        openURL: (URL) -> Void,
        showAlert: (String) -> Void
    ) {
        switch event {
        case .openOnboarding:
            openOnboarding()
        case .openExternalURL(let url):
            openURL(url)
        case .showMissingDependency(let message):
            showAlert(message)
        case .confirmInvalidURLs:
            break
        }
    }
}
```

- Wire `StatusBarController` to observe `pendingInteractionEvent`, call presenter, and clear event.

**Step 4: Run target tests**

Run:
- `xcodebuild ... -only-testing:YTDownloaderBarTests/AppInteractionPresenterTests`
- `xcodebuild ... -only-testing:YTDownloaderBarTests/AppViewModelInteractionEventTests`

Expected: PASS for both.

**Step 5: Commit**

```bash
git add YTDownloaderBar/UI/AppInteractionPresenter.swift YTDownloaderBar/UI/StatusBarController.swift YTDownloaderBar/UI/PanelView.swift YTDownloaderBarTests/AppInteractionPresenterTests.swift
git commit -m "refactor: present AppViewModel interaction events in UI layer"
```

### Task 4: UX Contract Pass for Required vs Optional Installer Messaging

**Skill refs:** `@test-driven-development`, `@macos-app-design`

**Files:**
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/UIStateModels.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/OnboardingView.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/Tabs/AdvancedTabView.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarUITests/YTDownloaderBarUITests.swift`

**Step 1: Write failing tests**

```swift
func testAdvisoryOptionalStateUsesOptionalActionSet() {
    let vm = makeViewModelWithOnlyOptionalMissing()
    XCTAssertEqual(vm.installerUIState, .advisoryOptional(["aria2c"]))
    XCTAssertFalse(vm.installerBlocksPrimaryWorkflow)
}
```

Add UI test:

```swift
func testOptionalToolsBannerShowsAdvisoryCopyOnly() throws {
    // launch configured so required tools present, optional missing
    // assert advisory copy appears and blocking copy does not appear
}
```

**Step 2: Run tests and confirm fail**

Run:
- `xcodebuild ... -only-testing:YTDownloaderBarTests/AppViewModelInstallStateTests`
- `xcodebuild ... -only-testing:YTDownloaderBarUITests/YTDownloaderBarUITests/testOptionalToolsBannerShowsAdvisoryCopyOnly`

Expected: FAIL for new assertions.

**Step 3: Implement minimal changes**

- Add explicit installer action contract (blocking vs advisory action set).
- Update popover/onboarding/advanced tab copy and buttons to honor contract.
- Keep required tools blocking semantics unchanged.

**Step 4: Run tests and verify pass**

Run same two commands.  
Expected: PASS.

**Step 5: Commit**

```bash
git add YTDownloaderBar/ViewModels/UIStateModels.swift YTDownloaderBar/ViewModels/AppViewModel.swift YTDownloaderBar/UI/PopoverView.swift YTDownloaderBar/UI/OnboardingView.swift YTDownloaderBar/UI/Tabs/AdvancedTabView.swift YTDownloaderBarTests/AppViewModelInstallStateTests.swift YTDownloaderBarUITests/YTDownloaderBarUITests.swift
git commit -m "feat: split required vs optional installer UX contracts"
```

### Task 5: Queue Glanceability in Popover/Menu State

**Skill refs:** `@test-driven-development`, `@macos-app-design`

**Files:**
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/UIStateModels.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/StatusBarController.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarUITests/YTDownloaderBarUITests.swift`

**Step 1: Write failing tests for queue glance model**

```swift
func testQueueGlanceStateIncludesActiveAndFailedSummary() {
    let vm = makeViewModelWithQueue()
    let glance = vm.queueGlanceState
    XCTAssertEqual(glance.pendingCount, 2)
    XCTAssertEqual(glance.failedCount, 1)
    XCTAssertFalse(glance.activeTitle.isEmpty)
}
```

Add UI assertion for popover queue summary label identifier.

**Step 2: Run tests and verify failure**

Run:
- `xcodebuild ... -only-testing:YTDownloaderBarTests/AppViewModelInstallStateTests`
- `xcodebuild ... -only-testing:YTDownloaderBarUITests/YTDownloaderBarUITests/testQueueAndPresetControlsExist`

Expected: FAIL due to missing queue glance contract/identifiers.

**Step 3: Implement minimal queue glance contract**

```swift
struct QueueGlanceState: Equatable {
    let pendingCount: Int
    let runningCount: Int
    let failedCount: Int
    let activeTitle: String
    let latestFailure: String?
}
```

- Render concise queue summary in popover.
- Keep menu status deterministic with same source of truth.

**Step 4: Re-run and verify pass**

Run same commands.  
Expected: PASS.

**Step 5: Commit**

```bash
git add YTDownloaderBar/ViewModels/UIStateModels.swift YTDownloaderBar/ViewModels/AppViewModel.swift YTDownloaderBar/UI/PopoverView.swift YTDownloaderBar/UI/StatusBarController.swift YTDownloaderBarTests/AppViewModelInstallStateTests.swift YTDownloaderBarUITests/YTDownloaderBarUITests.swift
git commit -m "feat: add queue glance contracts for popover and menu"
```

### Task 6: AppIntents Parity + Recommendation Contract Polish

**Skill refs:** `@test-driven-development`, `@openai-docs`

**Files:**
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/AppIntents/DownloaderIntents.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/Core/AppCommandBus.swift`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Test: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`

**Step 1: Write failing tests for recommendation/action parity**

```swift
func testLocalRecommendationSummaryHasStableFormat() {
    let vm = makeViewModelWithRecommendations()
    XCTAssertTrue(vm.localRecommendationSummary.contains("Suggested"))
}
```

Add command-bus action coverage for intent-invoked paths.

**Step 2: Run tests to verify failure**

Run:  
`xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests/AppViewModelInstallStateTests`

Expected: FAIL for new parity/recommendation expectations.

**Step 3: Implement minimal parity and polish**

- Ensure all intents call shared command-bus routes used by UI.
- Keep recommendation summary deterministic and stable for intent responses.

**Step 4: Re-run tests**

Run the same command; expected PASS.

**Step 5: Commit**

```bash
git add YTDownloaderBar/AppIntents/DownloaderIntents.swift YTDownloaderBar/Core/AppCommandBus.swift YTDownloaderBar/ViewModels/AppViewModel.swift YTDownloaderBarTests/AppViewModelInstallStateTests.swift
git commit -m "feat: align AppIntents with shared command and recommendation contracts"
```

### Task 7: Final Regression and Release Evidence Update

**Skill refs:** `@verification-before-completion`, `@macos-app-testing`

**Files:**
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/test-run-report.md`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/scenario-results.csv`
- Modify: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/SCENARIO_EXECUTION_MATRIX.md`

**Step 1: Run targeted unit/integration tests**

Run:

```bash
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests
```

Expected: PASS (all unit/integration tests).

**Step 2: Run UI tests**

Run:

```bash
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarUITests
```

Expected: PASS (UI suite).

**Step 3: Run full release gate**

Run:

```bash
make test-release
```

Expected: exit `0` with release-check evidence logs in `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/xcresults/`.

**Step 4: Update report artifacts and summaries**

- Update scenario matrix/report rows to reflect deterministic `S72` replacement and current gate result.
- Ensure file references in report are valid and consistent.

**Step 5: Commit**

```bash
git add docs/test-run-report.md docs/scenario-results.csv SCENARIO_EXECUTION_MATRIX.md
git commit -m "docs: publish deterministic auth scenario and final release evidence"
```

---

## Cross-Task Safety Rules

1. Do not stage unrelated workspace changes:
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj/project.xcworkspace/xcuserdata/fadelwaheed.xcuserdatad/UserInterfaceState.xcuserstate`
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj/xcshareddata/xcschemes/YTDownloaderBar.xcscheme`

2. After each task:
- `git status --short`
- keep commit scope limited to task files only.

3. Use explicit destination during test runs:
- `platform=macOS,arch=arm64`

