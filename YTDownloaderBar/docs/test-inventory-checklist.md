# Test Inventory Checklist

Last updated: 2026-02-17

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
| INV-010 | Popover workflow timeline/step controls | PASS |
| INV-011 | Full multi-scenario UI workflow | PASS |
| INV-012 | Settings navigation (core tabs) | PASS |
| INV-013 | Settings navigation (Library/Sites/Safety) | PASS |
| INV-014 | Diagnostics tab mode gating (Pro/Casual) | PASS |
| INV-015 | Advanced tab app/engine update controls | PASS |
| INV-016 | Safety blocked lane strict override controls | PASS |
| INV-017 | Install banner when required tools missing | PASS |
| INV-018 | Install banner hidden when tools present | PASS |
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

- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`
  - `testInstallCommandPreviewUsesDenoAndAria2FormulaNames`
  - `testUpdateCommandPreviewUsesDeterministicDenoRuntimeInstallCommand`

## Bugs Found + Fixed

- Hardened dependency command preview coverage to prevent regressions in:
  - Deno/yt-dlp-ejs install/update command generation
  - Homebrew package naming (`aria2` formula mapping vs `aria2c` executable name)
  - accidental `npm install` fallback usage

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

- Unit/integration: `278 passed, 0 failed`
- UI: `26 passed, 0 failed`
- Full suite: `304 passed, 0 failed`

## Remaining Risks

- Live website/extractor behavior can change outside test control (network/service drift).
- Desktop interruptions (external windows/dialogs) can affect UI automation stability; current run passed all UI cases with interruption handlers.
