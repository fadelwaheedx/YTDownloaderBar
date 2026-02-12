# YTDownloaderBar Improvement Program Design

Date: 2026-02-12  
Project: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar`

## 1. Approved Scope

This design defines a sequential improvement program that addresses all requested areas:

1. Release unblocking and deterministic regression gates
2. Architecture cleanup for UI side effects vs. domain logic
3. UX contract improvements for installer and queue visibility
4. AppIntents and local recommendation polish

Constraints and decisions:

- No hard deadline (`No fixed date`)
- Replace blocked scenario `S72` with a deterministic auth scenario
- Execute in this order: `Architecture -> UX -> AppIntents`

## 2. Program Architecture

The program is structured as four milestones:

### Milestone A: Release Gate Reset

- Replace scenario `S72` in:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/REAL_DATA_80_SCENARIOS.md`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/SCENARIO_EXECUTION_MATRIX.md`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/scenario-results.csv`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/test-run-report.md`
- Goal: remove private-account credential dependency from gating.

### Milestone B: Architecture Boundary Cleanup

- Keep business logic and state transitions in:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Move UI side effects behind an interaction boundary:
  - modal alerts
  - app/window open actions
  - external URL opening
- Outcome: `AppViewModel` emits typed state/events; UI layer owns presentation details.

### Milestone C: UX Contract Pass

- Unify installer behavior and copy in:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/OnboardingView.swift`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/UI/Tabs/AdvancedTabView.swift`
- Improve queue glanceability from shared state contracts:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/UIStateModels.swift`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Outcome: required tools feel blocking only when truly required; optional tools remain advisory.

### Milestone D: AppIntents + Recommendation Polish

- Ensure intent flows are thin adapters over shared command/state contract:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/AppIntents/DownloaderIntents.swift`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/Core/AppCommandBus.swift`
- Keep local recommendations deterministic and explainable:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/Core/RecentJobsStore.swift`

## 3. Component and Data Flow Design

### 3.1 Interaction Layer

Add an app interaction model that captures side-effect requests from domain state:

- Candidate events:
  - `showDependencyWarning`
  - `showInvalidURLDecision`
  - `openOnboarding`
  - `openExternalURL`
  - `showInstallOutcome`

Flow:

1. `AppViewModel` evaluates state and publishes event
2. View/controller renders alert/sheet/popover
3. User decision is fed back as action to `AppViewModel`
4. State contract updates and propagates to all surfaces

### 3.2 Unified State Contracts

Keep and extend:

- `InstallerUIState`
- `DownloadUIState`
- `MenuBarGlanceState`

Add minimal queue glance contract:

- active queue item summary
- pending/running/failed counts
- latest failure summary for quick recovery action

### 3.3 Intent Parity Rule

All actions from:

- menu bar UI
- panel UI
- popover UI
- AppIntents

must route through a single command and state path. No intent-only behavior branches.

## 4. Error Handling and Quality Model

### 4.1 Error Categorization

Single error categorization source in ViewModel/domain:

- `missingTool`
- `authCookies`
- `network`
- `formatUnavailable`
- `unknown`

UI components map categories to remediation actions; they do not reclassify errors.

### 4.2 Test Expansion Strategy

Use progressive gates:

1. Unit tests for state transitions and interaction-event emission
2. Integration tests for install stream teardown and multiprocess cancellation determinism
3. UI tests for tab navigation, debug actions, and installer advisory semantics
4. Release gate `make test-release` as final program check

### 4.3 Release Evidence

Keep evidence-based reporting in:

- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/docs/test-run-report.md`

All scenario matrix/report updates must remain consistent with artifacts and command logs.

## 5. Acceptance Criteria

Program is complete when all are true:

1. No release-critical scenario is blocked by unavailable private credentials.
2. `make test-release` exits successfully and report evidence is consistent.
3. UI side effects are decoupled from core ViewModel state logic.
4. Installer UX clearly differentiates required vs. optional tools.
5. Queue and recovery states are deterministic and visible in popover/menu.
6. AppIntents behavior is parity-aligned with UI command flows.

## 6. Risks and Mitigations

1. Refactor-induced behavior regressions  
Mitigation: add failing tests before behavior changes and validate targeted suites first.

2. UI test flake during menu-bar automation  
Mitigation: keep explicit destination and reuse existing cleanup logic in UI tests.

3. Documentation drift after scenario replacement  
Mitigation: update scenario source + matrix + report in one change set and verify consistency.

