# Comprehensive Test Plan - YTDownloaderBar

This document is the canonical detailed test architecture for YTDownloaderBar. It complements `PLANS.md` and defines coverage goals, suites, fixtures, CI lanes, and deterministic execution rules.

## 1) Scope and Goals
1. Minimum 80% code coverage for every non-UI core module.
2. High confidence in downloader correctness, safety, privacy, and updater reliability.
3. Deterministic PR test lanes with fixture-backed execution.
4. Extended nightly lanes for limited real-network confidence checks.

## 2) Test Taxonomy

### 2.1 Unit tests
1. Validate pure logic and deterministic transformations.
2. No network, no external processes unless faked.

### 2.2 Integration tests
1. Validate module boundaries:
   - process spawn/streaming
   - filesystem and persistence
   - updater workflows
   - policy evaluation with realistic preflight payloads

### 2.3 End-to-end tests
1. Validate complete user journeys across all major features.
2. Primary E2E lane is fixture-backed and deterministic.
3. Real-network E2E is nightly only and bounded.

### 2.4 UI smoke tests
1. Validate critical path wiring and screen flow in SwiftUI/XCUITest.
2. Keep assertions behavior-focused, not pixel/layout snapshots.

### 2.5 Security and privacy tests
1. Validate adult-blocking bypass resistance.
2. Validate cookies/credentials never leak into logs or diagnostics.
3. Validate diagnostics bundle redaction and bounded output.

### 2.6 Performance tests
1. Validate parser and queue behavior under load.
2. Validate large playlist handling and large log scenarios.

### 2.7 Reliability/chaos tests
1. Validate cancellation escalation and crash/restart recovery.
2. Validate disk-full and network-failure behavior.

### 2.8 Compatibility tests
1. Validate across Apple Silicon and Intel runners.
2. Validate supported macOS versions:
   - macOS 15.x (Sequoia lane)
   - macOS 26.x (current SDK lane)

## 3) Coverage Targets by Module

| Module | Target |
|---|---:|
| PreflightService | 90% |
| CapabilitiesBuilder | 95% |
| PlaylistValidator | 98% |
| DownloadJob model | 90% |
| CommandBuilder | 92% |
| ProcessRunner | 85% |
| ProgressParser | 96% |
| QueueManager | 88% |
| FileManagerService | 88% |
| YtDlpUpdater | 90% |
| SafetyPolicyEngine | 95% |
| CookieManager | 90% |
| LogRedactor | 98% |
| DiagnosticsBundler | 90% |
| RuntimeMutationLock | 95% |
| SiteProfileStore | 90% |
| Aggregate non-UI core | >=88% |

Exclusions:
1. UI layout/styling is excluded from coverage metrics.
2. UI behavior is validated via XCUITest smoke and E2E flows.

## 4) Unit Suite Design

### 4.1 PreflightService
1. Success decode path (valid JSON).
2. Malformed JSON fallback.
3. Exit-code and stderr category mapping.
4. Timeout handling and unknown capability fallback.

### 4.2 CapabilitiesBuilder
1. Formats/subtitles/chapters/live inference.
2. Playlist detection from metadata variants.
3. Confidence scoring (`high`, `medium`, `unknown`).
4. Sparse field handling without crashes.

### 4.3 PlaylistValidator
1. `single`, `full`, `range` mode validity.
2. `X>=1`, `Z>=X`, integer range bounds.
3. Canonical normalization and user-facing errors.

### 4.4 CommandBuilder
1. Default/YouTube/Power profile flags.
2. Playlist flags mapping.
3. Auth/cookie/proxy flag emission.
4. Safe command preview redaction.
5. Overwrite policy emission (`ask`, `skip`, `overwrite`) and deterministic conflict strategy flags.

### 4.5 ProgressParser
1. Prefix parsing:
   - `download:`
   - `postprocess:`
   - `retry:`
   - `before_dl:`
   - `after_move:`
2. Partial chunk buffering and out-of-order events.

### 4.6 SafetyPolicyEngine
1. Off/Balanced/Strict decisions.
2. Domain allow/deny + punycode normalization.
3. Extractor-key blocks.
4. Generic extractor strict deny.
5. Reason-code emission consistency.

### 4.7 CookieManager
1. Browser cookie mode config.
2. cookies.txt import validation.
3. Secure storage reference behavior.

### 4.8 LogRedactor and DiagnosticsBundler
1. Redaction of cookies, proxy creds, headers, tokens.
2. Bundle composition and size/retention bounds.
3. Truncation markers for oversized logs.

### 4.9 YtDlpUpdater
1. Verify signature/hash.
2. Atomic `.new` promote and `.prev` rollback.
3. Quarantine removal and exec-bit handling.
4. Active-job update lock behavior.
5. EJS trust policy host/key rotation verification and fail-closed fallback.

### 4.10 QueueScheduler and SettingsStore guardrails
1. Concurrency bounds clamp on restore (`casual=2`, `pro=1...4`, fragments `1...8`).
2. Invalid persisted settings auto-repair behavior.
3. Atomic Ask-overwrite conflict event generation.

## 5) Integration Suite Design

## 5.1 Process boundary scenarios
1. Merged stdout/stderr streaming behavior.
2. Chunked output parsing correctness.
3. Timeout and nonzero exit handling.

## 5.2 Preflight and capability boundary
1. Stubbed yt-dlp preflight outputs for:
   - standard video
   - playlist
   - live
   - auth-required
   - malformed/partial JSON

## 5.3 Queue and persistence boundary
1. Concurrency limit enforcement.
2. Restart recovery and state remapping.
3. Retry and cancellation state transitions.
4. Restored out-of-range concurrency values are clamped before scheduling.

## 5.4 Cancellation boundary
1. SIGINT -> SIGTERM -> SIGKILL escalation timers.
2. Resume behavior with partial files.

## 5.5 Updater boundary
1. Valid update apply path.
2. Verification failures reject install.
3. Health-check failure triggers rollback.
4. Update blocked while queue active.
5. Trust-policy rotation rejects unsigned host/key changes.

## 5.6 Safety policy boundary
1. Redirect/shortener re-evaluation.
2. Strict generic-extractor block.
3. Explainable decision + audit entries.

## 5.7 Privacy boundary
1. Cookie and secret handling never appears in logs/bundles.
2. Command copy output remains redacted.
3. Ask-overwrite conflict decisions are logged without leaking sensitive paths in telemetry.

## 6) Full End-to-End Scenarios

## 6.1 Core journeys
1. Single URL casual flow.
2. Pro flow with advanced options.
3. Audio-only and MP4-compatible presets.

## 6.2 Playlist journeys
1. Playlist single item mode.
2. Playlist full mode.
3. Playlist range valid and invalid paths.
4. Playlist with unavailable entries.

## 6.3 Queue journeys
1. Start all, cancel all, clear completed.
2. Per-item retry/cancel/reveal.
3. Concurrency and ordering behavior.

## 6.4 Recovery journeys
1. Cancel and resume.
2. Crash/relaunch and queue restoration.

## 6.5 Site-aware UI journeys
1. Capability-specific section visibility.
2. Unknown capability fallback behavior.

## 6.6 Safety journeys
1. Off/Balanced/Strict mode behavior.
2. Strict override with PIN and audit.
3. Redirect/punycode/direct-media bypass attempts.

## 6.7 Auth/privacy journeys
1. Browser cookies path.
2. cookies.txt import path.
3. Diagnostics export with redaction verification.

## 6.8 Updater/diagnostics journeys
1. Idle update check/apply.
2. Update while active queue blocked/deferred.
3. Failed update rollback.

## 6.9 UI smoke journeys
1. Section navigation.
2. Casual/Pro mode switching.
3. Critical controls and action wiring.

## 7) Fixture Strategy and Naming
1. Location:
   - `YTDownloaderBarTests/Fixtures/preflight/`
   - `YTDownloaderBarTests/Fixtures/progress/`
   - `YTDownloaderBarTests/Fixtures/policy/`
   - `YTDownloaderBarTests/Fixtures/updater/`
   - `YTDownloaderBarTests/Fixtures/cookies/`
2. Naming:
   - `<domain_or_feature>__<scenario>__yt<version_tag>__v<schema>.json|log|txt`
3. Maintain fixture version metadata with:
   - yt-dlp version
   - fixture schema version
   - capture timestamp

## 8) Fixture Update Policy (yt-dlp version changes)
1. Pin fixture baseline version.
2. On yt-dlp upgrade:
   - run fixture verification job
   - diff capability extraction outputs
   - update changed fixtures only with changelog notes
3. Retain previous baseline fixtures for one prior version to detect regressions.

## 9) Determinism and Anti-Flake Rules
1. PR lanes must avoid uncontrolled network dependencies.
2. Use stub runner/process fixtures for deterministic streams.
3. No random sleeps without bounded timeout controls.
4. Nightly real-network runs are bounded and non-blocking for PRs.

## 10) CI Workflow

## 10.1 Fast PR checks
1. `xcodegen`
2. Unit + integration tests with coverage enabled.
   - `xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests -enableCodeCoverage YES -resultBundlePath build/PR-Tests.xcresult`
3. UI smoke subset.
   - `xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests`
4. Coverage gates enforced.
   - `xcrun xccov view --report --json build/PR-Tests.xcresult > build/coverage-report.json`
   - `python3 scripts/check_coverage.py --input build/coverage-report.json --threshold-core 80 --threshold-module-default 85`

## 10.2 Nightly extended checks
1. Full unit/integration/UI suite.
2. Performance and reliability/chaos suite.
3. Limited real-network E2E suite.
4. Compatibility matrix (Intel + Apple Silicon, supported macOS versions).

## 10.4 Coverage gate policy
1. Gate on non-UI core modules only.
2. Fail build if:
   - any module listed in section 3 drops below its target
   - aggregate non-UI core coverage drops below 88%
3. Publish `build/coverage-report.json` as PR artifact when gate fails.

## 12) Detailed deterministic case matrix (automation-ready)

| ID | Type | Preconditions | Inputs | Steps | Expected | Failure + Recovery |
|---|---|---|---|---|---|---|
| TC-001 | Unit | Valid preflight fixture | standard video JSON | run `CapabilitiesBuilder` | `hasFormats=true`, confidence `high` | malformed fields -> `unknown` confidence |
| TC-002 | Unit | Sparse preflight fixture | missing subtitles/chapters | derive capabilities | unsupported sections hidden | fallback banner in Pro |
| TC-003 | Unit | playlist mode range | X=3, Z=7 | validate | emits valid `3-7` | invalid inputs blocked |
| TC-004 | Unit | strict safety mode | blocked domain URL | evaluate policy | `block` + reason code | override requires PIN |
| TC-005 | Unit | strict mode + generic extractor | allowlist empty | evaluate | generic blocked | add to allowlist with PIN |
| TC-006 | Unit | redaction rules loaded | logs with cookies/header/proxy | sanitize text | secrets masked | export blocked if sanitize fails |
| TC-007 | Unit | updater manifest fixture | valid signature/hash | verify package | verification passes | mismatch -> reject package |
| TC-008 | Unit | persisted settings corrupted | concurrency=0, fragments=99 | load settings | values clamped | auto-repair audit entry |
| TC-009 | Integration | fake runner stream | split progress chunks | parse stream | ordered progress updates | parse error counter increments |
| TC-010 | Integration | queue has active job | trigger engine apply | runtime lock check | update deferred until idle | deferred status visible |
| TC-011 | Integration | staged engine invalid | apply + health check | install flow | rollback to `.prev` | runtime marked unhealthy |
| TC-012 | Integration | output policy Ask | existing destination file | finalize output | no silent overwrite | safe-rename on late conflict |
| TC-013 | Integration | pending queued job in store | app launch restore | restore flow | job resumes queued | invalid payload -> failed state |
| TC-014 | Integration | running job process | cancel request | SIGINT→TERM→KILL | job ends canceled | forced cancel state if hung |
| TC-015 | Integration | trust policy update fixture | unsigned host/key rotation | apply rotation | rejected, fail-closed | prompt policy/app update |
| TC-016 | E2E | Casual mode | single valid URL | paste -> queue -> start | completes with basic UI only | invalid URL message shown |
| TC-017 | E2E | Pro mode + supported subs | URL with captions | enable subtitles + run | subs options visible + applied | hidden if unsupported |
| TC-018 | E2E | playlist URL | range X..Z | run with range | only selected items downloaded | X>Z validation error |
| TC-019 | E2E | blocked short URL | redirect to denied domain | paste + preflight | blocked at safety gate | explainable reason shown |
| TC-020 | E2E | diagnostics export | failed job with sensitive data | export bundle | redacted files + size cap | partial export lists missing artifacts |

## 10.3 Artifacts and flake policy
1. Upload failure artifacts only:
   - logs
   - diagnostics bundle
   - coverage report
2. Retry policy:
   - no retry for blocker security/privacy tests
   - max one retry for non-security nightly flakes
3. Flaky tests require ticket owner and stabilization SLA.

## 11) Known Automation Limits and Mitigations
1. Third-party site behavior drift:
   - mitigate with nightly real-network smoke + fixture refresh.
2. Browser-specific cookie internals:
   - mitigate with mocked unit/integration + periodic manual compatibility checks.
3. Gatekeeper/notarization runtime variance:
   - mitigate with release-candidate manual validation on clean machines.
