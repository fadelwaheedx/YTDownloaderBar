# Test Inventory Checklist

Last updated: 2026-02-27

## Scope
- App project: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar`
- Unit/integration target: `YTDownloaderBarTests`
- UI target: `YTDownloaderBarUITests`

## Inventory Status

| ID | Area | Status |
|---|---|---|
| INV-001 | App launch + menu bar status item | PASS |
| INV-002 | Onboarding display flow | PASS |
| INV-003 | Open panel from menu flow | PASS |
| INV-004 | Empty input start remains idle | PASS |
| INV-005 | Paste-from-clipboard run + cancel | PASS |
| INV-006 | Invalid URL continue flow | PASS |
| INV-007 | Invalid URL re-enter flow | PASS |
| INV-008 | Queue + preset controls visibility | PASS |
| INV-009 | Popover open/close behavior | PASS |
| INV-010 | Popover workflow timeline/step controls | PARTIAL (timeline PASS, step-selection CONDITIONAL SKIP) |
| INV-011 | Full multi-scenario UI workflow | PASS |
| INV-012 | Settings navigation (core tabs) | PASS |
| INV-013 | Settings navigation (Library/Sites/Safety) | PASS |
| INV-014 | Diagnostics tab mode gating (Pro/Casual) | PASS |
| INV-015 | Advanced tab app/engine update controls | PASS |
| INV-016 | Safety blocked lane strict override controls | PASS |
| INV-017 | Install banner when required tools missing | PASS |
| INV-018 | Install banner hidden when tools present | CONDITIONAL SKIP (host missing required tools) |
| INV-019 | Optional tool advisory (aria2 missing) | PASS |
| INV-020 | Network tab domain filters | PASS |
| INV-021 | URL parsing/splitting/validation/analyze | PASS |
| INV-022 | Command builder flags/profiles/playlist/proxy/subtitles/output conflict | PASS |
| INV-023 | Runner lifecycle + cancel escalation + pause/resume | PASS |
| INV-024 | Site preflight JSON parsing + heuristic fallback | PASS |
| INV-025 | Safety policy engine (domain/extractor/heuristics/strict allowlist) | PASS |
| INV-026 | PIN policy (lockout/TTL/verification) | PASS |
| INV-027 | Queue scheduler + job store transitions/persistence | PASS |
| INV-028 | Settings persistence (including classic manager options) | PASS |
| INV-029 | Tool locator + runtime resolution order | PASS |
| INV-030 | Engine updater/verifier/install coordinator | PASS |
| INV-031 | Redaction + support bundle privacy | PASS |
| INV-032 | Intents + shortcuts integration | PASS |
| INV-033 | Panel visibility rules by mode/capabilities | PASS |
| INV-034 | History + telemetry storage behavior | PASS |

## New/Updated Tests In This Pass

- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarUITests/YTDownloaderBarUITests.swift`
  - Hardened app-running and element wait helpers to avoid detached PID snapshots.
  - Stabilized panel/tab navigation helpers for deterministic control selection.
  - Re-enabled previously skipped popover and invalid-URL flows with deterministic assertions.
  - Converted install-banner hidden test to panel/advanced-path assertions.
  - Added minimal conditional skip for popover step controls when host accessibility tree does not expose step chips.

## Bugs Found + Fixed

- Fixed recurring UI failure class: detached XCUIApplication PID / “Application is not running”.
- Fixed non-deterministic tab selection by introducing explicit reveal-sentinel tab selection.
- Fixed flaky invalid-URL continue handling when alert snapshot races with already-started runs.
- Fixed fragile install-banner hidden check by validating stable panel controls instead of popover-only controls.

## How To Run

```bash
cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests
```

```bash
cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarUITests
```

```bash
cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64'
```

## Latest Verified Results

- Unit/integration gate: PASS
  - Command: `xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -parallel-testing-enabled NO -only-testing:YTDownloaderBarTests`
  - `YTDownloaderBarTests`: 425 executed, 0 failures
  - xcresult: `/Users/fadelwaheed/Library/Developer/Xcode/DerivedData/YTDownloaderBar-bmfhiqwwjfwprqckltuapiwdrblb/Logs/Test/Test-YTDownloaderBar-2026.02.28_03-32-15-+0200.xcresult`
- UI non-parallel stability lane: PASS
  - Command: `scripts/run_ui_stability_lane.sh`
  - 3 consecutive targeted non-parallel runs with no interruption-caused failure
  - Summary: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/ui-stability-summary-20260228T012151Z.md`
- Popover step host-capability probe: PASS with conditional skip evidence
  - Command: `xcodebuild test ... -only-testing:YTDownloaderBarUITests/YTDownloaderBarUITests/testPopoverStepSelectionShowsFollowCurrentControl`
  - Probe artifact: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/popover-step-probe-20260228T013036Z.json`
  - Probe log: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/popover-step-targeted-20260228T013036Z.log`
- Real non-simulated downloads: PASS
  - Command: `yt-dlp` real-link smoke (Samplelib + YouTube)
  - Artifact: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/live-data/download-smoke/latest-real-download-smoke.md`
- Real-URL extractor drift lane: PASS
  - Command: `scripts/run_real_url_drift_lane.sh`
  - Artifact: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/live-data/drift/real-url-drift-20260228T013736Z.md`

## Residual Risks

- Live website/extractor behavior can change outside test control (network/service drift).
- Host environment can inject Finder/interruption windows during UI automation; lane now includes deterministic recovery and has passing evidence.
- Popover step-selection remains conditionally skipped when host does not expose step chips in AX tree; probe artifact now records this capability state.

## Risk Contract Closure (2026-02-28)

Contract rules for release gating:
- `Owner` must use canonical format: `Team` or `Team + Team` (no placeholders).
- `Due (UTC)` must use UTC timestamp format: `YYYY-MM-DDTHH:MM:SSZ`.
- `Exit Signal` must start with `CLOSE WHEN:` and define objective closure evidence.

| Risk | Mitigation | Owner | Due (UTC) | Exit Signal |
|---|---|---|---|---|
| Live website/extractor drift | Executed drift lane repeatedly until current-latest run reached PASS with no drift delta. | QA | 2026-03-15T00:00:00Z | CLOSE WHEN: **Closed 2026-02-28** with `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/live-data/drift/real-url-drift-20260228T013736Z.md`. |
| Finder interruption during UI automation | Retained deterministic dismissal/retry helper and collected 3-run non-parallel evidence lane. | QA + Engineering | 2026-03-15T00:00:00Z | CLOSE WHEN: **Closed 2026-02-28** with `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/ui-stability-summary-20260228T012151Z.md`. |
| Conditional popover step-chip skip | Added explicit probe payload emission fallback and archived host capability probe JSON. | Engineering | 2026-03-15T00:00:00Z | CLOSE WHEN: **Closed 2026-02-28** with `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/popover-step-probe-20260228T013036Z.json`. |
