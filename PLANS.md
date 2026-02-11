# PLANS.md

## Current Plan: YTDownloaderBar ANPP Stabilization + Advanced UX Modernization

### Scope and Objective
Ship one integrated release of `YTDownloaderBar` that is trustworthy under dependency failures, deterministic under concurrent workloads, and aligned with Apple-native menu bar utility expectations.

Primary outcomes:
1. Installer state is policy-driven and never misleading.
2. Install and download logs remain serialized under all process modes.
3. Settings/onboarding/popover/menu flows are modernized with clear state contracts.
4. Apple ecosystem integrations (`AppIntents`, start-at-login, shortcuts) are production-ready.
5. Release quality is enforced by automated and real-data regression gates.

---

## ANPP Alignment Review Snapshot

### 1) Strategy (Trust + Ecosystem Continuity)
- **Already implemented**:
  - Tool policy split exists (`required`: `yt-dlp`, `ffmpeg`; `optional`: `aria2c`).
  - Install completion maps to `.idle` or `.partial(...)`, not `.success`.
- **Open gaps**:
  - Banner behavior and onboarding copy must consistently treat optional tools as advisory only.
  - Privacy explanation for Terminal automation must be visible in onboarding and settings support text.

### 2) Intelligence (Local + Proactive)
- **Already implemented**:
  - `AppIntents` scaffolding is present.
- **Open gaps**:
  - Add deterministic on-device recommendation heuristics from recent jobs.
  - Add error-category remediation actions surfaced in popover/debug tab.

### 3) Design (Glanceable + Fluid)
- **Already implemented**:
  - Tabbed settings IA and debug utilities exist.
- **Open gaps**:
  - Replace placeholder shortcut UX with true recorder and conflict handling.
  - Tighten menu enable/disable rules from unified runtime state.

### 4) Engineering (Concurrency + System Services)
- **Already implemented**:
  - Multiprocess runner safety improved.
  - Install diagnostics service exists.
  - `StartupService` wrapper exists.
- **Open gaps**:
  - Complete install-stream teardown safety and race-focused tests.
  - Ensure `startAtLogin` setting is fully bound end-to-end in UI flow.

---

## Fixed Execution Order (Do Not Reorder)

### Phase 0: Baseline Verification (pre-change)
1. Regenerate project with `xcodegen`.
2. Run targeted tests first:
   - `xcodebuild test ... -only-testing:YTDownloaderBarTests`
   - `xcodebuild test ... -only-testing:YTDownloaderBarUITests`
3. Record failing tests and current xcresult paths before edits.

### Phase 1: Trust and Policy Contracts (P0)
1. **Tool policy as single source of truth**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/Core/Models.swift`
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
  - `YTDownloaderBar/YTDownloaderBar/UI/OnboardingView.swift`
  - `YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
- Actions:
  - Ensure missing-required and missing-optional are derived only from `ToolPolicy`.
  - Ensure installer banner blocks only for required gaps.
  - Keep optional gaps as advisory state with non-blocking language.

2. **Apple Events trust messaging**
- File: `YTDownloaderBar/YTDownloaderBar/Resources/Info.plist`
- Actions:
  - Keep `NSAppleEventsUsageDescription` present and specific.
  - Mirror same purpose text in onboarding help copy.

### Phase 2: Reliability and Concurrency (P0)
1. **Install logging serialization**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
  - `YTDownloaderBar/YTDownloaderBar/Core/InstallDiagnosticsService.swift`
  - `YTDownloaderBar/YTDownloaderBar/Core/LogWriter.swift`
- Actions:
  - Route all install stdout/stderr via one serialized writer path.
  - Clear readability handlers before process/file-handle close.
  - Guarantee no write-after-close paths.

2. **Cancellation and teardown determinism**
- File: `YTDownloaderBar/YTDownloaderBar/Core/Runner.swift`
- Actions:
  - Ensure all child workers terminate on cancel in parallel mode.
  - Keep playlist URL fetch parsing stdout-only; stderr cannot pollute URL stream.

### Phase 3: Platform Intelligence and Automation (P1)
1. **AppIntents completion**
- Files: `YTDownloaderBar/YTDownloaderBar/AppIntents/*.swift`
- Actions:
  - Verify intent discovery and execution flow for:
    - download from clipboard
    - open panel
    - install missing tools
    - start download

2. **Local recommendation layer**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
  - `YTDownloaderBar/YTDownloaderBar/Core/RecentJobsStore.swift`
- Actions:
  - Add deterministic heuristic suggestions (preset/output/media type).
  - Keep logic fully local and explainable.

### Phase 4: UX Modernization and Interaction Contracts (P1)
1. **Shortcuts recorder and conflicts**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/Core/ShortcutService.swift`
  - `YTDownloaderBar/YTDownloaderBar/UI/Tabs/ShortcutsTabView.swift`
- Actions:
  - Replace placeholder entry with recorder UX.
  - Validate duplicates/reserved combinations.

2. **Menu and popover state contracts**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/UI/StatusBarController.swift`
  - `YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/UIStateModels.swift`
- Actions:
  - Drive enable/disable rules from unified runtime state.
  - Ensure Start/Stop labels and behavior are deterministic.

3. **Support diagnostics UX**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/UI/Tabs/DebugTabView.swift`
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Actions:
  - Keep `Copy Debug Info` and `Export Support Bundle` with stable payload schema.

### Phase 5: System Integration (P1)
1. **Start-at-login actual wiring**
- Files:
  - `YTDownloaderBar/YTDownloaderBar/Core/StartupService.swift`
  - `YTDownloaderBar/YTDownloaderBar/UI/Tabs/GeneralTabView.swift`
  - `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
- Actions:
  - Bind toggle to `SMAppService.mainApp.register/unregister`.
  - Surface status and failure reasons in diagnostics.

### Phase 6: Test Expansion and Release Gates (P0/P1)
1. **Unit tests**
- Files:
  - `YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`
  - `YTDownloaderBar/YTDownloaderBarTests/ShortcutServiceTests.swift`
  - `YTDownloaderBar/YTDownloaderBarTests/StartupServiceTests.swift`
- Coverage:
  - required vs optional install mapping
  - banner hide/show transitions
  - shortcut recorder validation
  - startup service registration mapping

2. **Integration tests**
- File: `YTDownloaderBar/YTDownloaderBarTests/RunnerIntegrationTests.swift`
- Coverage:
  - background/install log ordering
  - multiprocess cancel completeness
  - stderr-safe playlist enumeration

3. **UI tests**
- File: `YTDownloaderBar/YTDownloaderBarUITests/YTDownloaderBarUITests.swift`
- Coverage:
  - onboarding display
  - install banner behavior
  - popover open/close
  - run/cancel workflow
  - full multi-scenario workflow
  - tab navigation and debug actions

4. **Release gate command**
- Files:
  - `YTDownloaderBar/Makefile`
  - `YTDownloaderBar/scripts/test_release.sh`
- Command:
  - `make test-release`
- Gate contents:
  - full `xcodebuild test`
  - `macos_release_check.sh` execution
  - summarized pass/fail output and artifact pointers

### Phase 7: Real-Data Regression Pack (P1)
1. Single video:
- `https://youtu.be/0X-b60JjHU8?si=qOZ559Y0H4VuzYpH`
2. RD playlist smoke only:
- `https://www.youtube.com/watch?v=o62D7cX3hs4&list=RDo62D7cX3hs4`
3. Stable deterministic playlist:
- `https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw`
4. Validate:
- start/progress/cancel/resume
- no stuck state
- no log corruption
- expected menu/popover transitions

---

## Acceptance Criteria
1. Install flow never reports success while required tools are missing.
2. Optional-tool absence is advisory, not blocking.
3. No interleaved/corrupt install or download log lines under stress.
4. Start-at-login toggle controls real system registration.
5. Unit + integration + UI suites pass under `xcodebuild`.
6. `make test-release` exits 0 with release-check evidence.
7. Real-data regression completes for single link + stable playlist, and RD smoke run is non-flaky.

---

## Risks and Mitigations
1. **UI test flake from lingering debug sessions**
- Mitigation: keep aggressive process cleanup in UI test setup and verify no orphan app/debugserver before each test class.
2. **Homebrew output format changes**
- Mitigation: parse stream line-by-line without fragile token assumptions; preserve raw log fallback.
3. **System permission variance (Apple Events/Login Items)**
- Mitigation: surface clear diagnostics and retry paths in UI.

---

## Assumptions
1. Target platform is macOS 14+.
2. App remains menu bar agent (`LSUIElement=true`).
3. Distribution is direct-notarized in this cycle.
4. No cloud AI dependencies are introduced.
5. Downloader command semantics remain unchanged except policy and reliability hardening.
