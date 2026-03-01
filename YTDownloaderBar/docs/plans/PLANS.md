# PLANS.md

## Current Plan: YTDownloaderBar Unified Implementation Plan (Gap-Closed)

## 0) Mission
Deliver a direct-distribution macOS SwiftUI downloader that is secure, deterministic, and supportable while preserving full yt-dlp power in Pro mode.

This plan is deduplicated, requirement-complete, and decision-complete.

---

## 1) Non-Negotiables
1. Platform: macOS universal app, direct distribution only.
2. Runtime:
   - yt-dlp standalone in Application Support
   - bundled ffmpeg/ffprobe + node inside app resources
3. Must support:
   - queue + persistence + recovery
   - parseable progress
   - safe cancellation escalation
   - history
   - site-aware capability UI
   - playlist single/full/range
   - adult-content blocking (Balanced default + Strict allowlist + PIN overrides)
   - Casual and Pro modes
4. No feature may bypass site-aware UI constraints or safety policy.

---

## 2) Gap Closure Decisions (Final, Locked)

### 2.1 EJS/Node trust and execution policy
1. Supported EJS source is only `ejs:github`.
2. Runtime command always sets `--js-runtimes node --remote-components ejs:github`.
3. Component download is treated as untrusted until verification:
   - allowlist source host check
   - integrity check against signed manifest metadata
4. Verification failure is fail-closed:
   - block affected YouTube job start
   - show user-facing reason + diagnostics action
5. No hidden fallback to unverified component execution.

### 2.2 Runtime mutation lock (updates vs active jobs)
1. Engine/dependency update apply/check operations are blocked while any job is active in:
   - `fetchingInfo`, `preparing`, `downloading`, `postprocessing`
2. Update actions show explicit "queued until idle" state.

### 2.3 Safety bypass prevention
1. Safety policy is evaluated at three gates:
   - input URL gate
   - preflight resolved domain/extractor gate
   - pre-download execution gate
2. Strict mode denies generic extraction unless explicitly allowlisted.
3. Redirects/shorteners are normalized and re-evaluated before execution.

### 2.4 PIN override policy
1. Strict overrides require PIN.
2. PIN failures:
   - max attempts: 5
   - cooldown: 15 minutes after lockout
3. Successful strict override TTL: 10 minutes, then re-prompt.
4. All overrides are audit logged.

### 2.5 Capability fallback policy
1. If preflight fails or metadata is insufficient:
   - capability confidence is `unknown`
   - Casual mode shows only minimal safe controls
   - Pro mode can expose guarded manual controls with warning banner

### 2.6 Privacy/log retention policy
1. Central redaction pipeline applies to:
   - logs
   - support bundle
   - copy-command output
2. Redact:
   - cookies
   - proxy credentials
   - auth headers
   - sensitive query tokens
3. Retention:
   - per-job log soft cap: 5 MB (truncate with marker)
   - keep logs for 30 days
   - support bundle cap: 20 MB

### 2.7 Concurrency bounds and defaults
1. Casual mode global concurrency is fixed at `2` active jobs.
2. Pro mode global concurrency is configurable in `1...4` (default `2`).
3. Per-job fragment concurrency defaults to `4` and is bounded to `1...8`.
4. Queue scheduler enforces bounds even if persisted settings are out of range.

### 2.8 Atomic overwrite policy (`Ask`)
1. `Ask` prompt is resolved before process spawn and persisted in the job snapshot.
2. Output is staged to temp path and finalized with atomic rename where possible.
3. If a conflict appears after start:
   - `Ask` degrades to safe rename (suffix strategy), never silent overwrite
   - action is recorded in job events and diagnostics summary

### 2.9 EJS trust host/key rotation operations
1. EJS trust metadata is versioned and signed in app-shipped policy files.
2. Runtime accepts only trusted host set from policy; unknown hosts are blocked.
3. Key rotation is applied only from signed policy updates.
4. On rotation mismatch, execution fails closed with user action:
   - `Update app to refresh trust policy`
   - `Retry after policy sync`

### 2.10 Managed dependency updater scope (non-app-bundle mutation)
1. Updatable dependencies are managed outside the signed app bundle in:
   - `~/Library/Application Support/YTDownloaderBar/dependencies/<tool>/`
2. Managed dependency set includes:
   - `ffmpeg`
   - `ffprobe`
   - `node`
   - optional `aria2c`
   - optional `AtomicParsley`
3. Dependency updates use signed manifests + checksum verification, staged install, atomic promote, and rollback on health-check failure.
4. Runtime never mutates `YourApp.app/Contents/Resources`; bundled binaries remain fallback-only.
5. Dependency apply/check is blocked while queue has active jobs and resumes when idle.

### 2.11 Classic download manager UX and pause/resume persistence contract
1. Downloads flow must expose a `New Download` modal:
   - `URL:` label
   - text field
   - `Download` and `Cancel` actions
2. Each queued item must expose a Details surface (single reusable sheet in-app) with title contract:
   - downloading: `"{percent}%  {filename}"`
   - paused: `"Paused - {filename}"`
3. Details tabs are required and fixed:
   - `Download`
   - `Options`
   - `Connections`
4. Pause/Resume semantics are fixed:
   - `Pause` sends SIGINT, keeps partials, marks paused
   - `Resume` uses prior args and `--continue` when resumable
   - `Cancel` keeps partials; separate `Remove & Delete Partial Files` action removes artifacts
5. Completion dialog is user-controlled:
   - `Show Completion Dialog` setting gates display
   - dialog title `Download Completed`
   - actions: `Open Folder`, `Open`, `Close`
6. JSON job sidecar persistence is required for details/pause-resume continuity:
   - path: `~/Library/Application Support/YTDownloaderBar/jobs_v3.json`
   - written on each state transition and periodic active progress sync
   - restored on launch; paused jobs expose Resume only when partials exist
7. SQLite queue store remains scheduler source-of-truth; JSON sidecar is UI/details snapshot source-of-truth.

---

## 3) Architecture Overview
1. App shell: sidebar `NavigationSplitView`.
2. Main flow:
   - Input -> Preflight -> Capability Derivation -> Safety Decision -> Queue Persist -> Run -> Parse -> Finalize -> History
3. Update flow:
   - App update (Sparkle) separate from engine/dependency update.
4. Runtime resolution order:
   - managed binaries in Application Support (yt-dlp + managed dependencies)
   - bundled binaries in app resources (fallback)
   - system fallback only for explicitly allowed tools

---

## 4) Core Modules (Implementation Map)

### 4.1 State and contracts
1. `YTDownloaderBar/YTDownloaderBar/Core/Models.swift`
2. `YTDownloaderBar/YTDownloaderBar/ViewModels/UIStateModels.swift`

### 4.2 Orchestration
1. `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`

### 4.3 Queue and persistence
1. `YTDownloaderBar/YTDownloaderBar/Core/Queue/DownloadJobStore.swift`
2. `YTDownloaderBar/YTDownloaderBar/Core/Queue/QueueScheduler.swift`

### 4.4 Execution and parsing
1. `YTDownloaderBar/YTDownloaderBar/Core/CommandBuilder.swift`
2. `YTDownloaderBar/YTDownloaderBar/Core/Runner.swift`
3. `YTDownloaderBar/YTDownloaderBar/Core/Progress/ProgressEventParser.swift`
4. `YTDownloaderBar/YTDownloaderBar/Core/Progress/FFmpegProgressParser.swift`

### 4.5 Preflight and capability inference
1. `YTDownloaderBar/YTDownloaderBar/Core/SitePreflightService.swift` (new)
2. `YTDownloaderBar/YTDownloaderBar/Core/SiteCapabilityDeriver.swift` (new)
3. `YTDownloaderBar/YTDownloaderBar/Core/SiteProfileStore.swift` (new)

### 4.6 Safety system
1. `YTDownloaderBar/YTDownloaderBar/Core/Safety/SafetyPolicyEngine.swift` (new)
2. `YTDownloaderBar/YTDownloaderBar/Core/Safety/SafetyAuditStore.swift` (new)
3. `YTDownloaderBar/YTDownloaderBar/Core/Safety/PINService.swift` (new)

### 4.7 Runtime/update services
1. `YTDownloaderBar/YTDownloaderBar/Core/Runtime/DependencyRuntimeManager.swift` (new)
2. `YTDownloaderBar/YTDownloaderBar/Core/Runtime/DependencyUpdateService.swift` (new)
3. `YTDownloaderBar/YTDownloaderBar/Core/Update/AppUpdateService.swift`
4. `YTDownloaderBar/YTDownloaderBar/Core/Update/EngineUpdateService.swift`
5. `YTDownloaderBar/YTDownloaderBar/Core/Update/EngineManifestVerifier.swift`
6. `YTDownloaderBar/YTDownloaderBar/Core/Update/EngineInstallCoordinator.swift`

### 4.8 Privacy and diagnostics
1. `YTDownloaderBar/YTDownloaderBar/Core/LogRedactor.swift` (new)
2. `YTDownloaderBar/YTDownloaderBar/UI/DiagnosticsView.swift` (new)

### 4.9 UI shell and screens
1. `YTDownloaderBar/YTDownloaderBar/UI/AppShellView.swift` (new)
2. `YTDownloaderBar/YTDownloaderBar/UI/Tabs/DownloadsTabView.swift`
3. `YTDownloaderBar/YTDownloaderBar/UI/LibraryHistoryView.swift` (new)
4. `YTDownloaderBar/YTDownloaderBar/UI/SitesProfilesView.swift` (new)
5. `YTDownloaderBar/YTDownloaderBar/UI/SafetyView.swift` (new)
6. `YTDownloaderBar/YTDownloaderBar/UI/Tabs/SettingsRootView.swift` (or existing Settings root refactor target)

### 4.10 Classic manager extensions (existing file patch scope)
1. `YTDownloaderBar/YTDownloaderBar/Core/Models.swift`
   - details/pause-resume/persistence fields
2. `YTDownloaderBar/YTDownloaderBar/Core/SettingsStore.swift`
   - classic options persistence keys
3. `YTDownloaderBar/YTDownloaderBar/Core/CommandBuilder.swift`
   - bandwidth/connections flag mapping
4. `YTDownloaderBar/YTDownloaderBar/Core/Runner.swift`
   - pause intent and resumable-friendly process lifecycle
5. `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift`
   - details view model orchestration, completion dialog trigger, JSON sidecar save/restore
6. `YTDownloaderBar/YTDownloaderBar/UI/Tabs/DownloadsTabView.swift`
   - new download modal, details sheet tabs, pause/resume controls

---

## 5) Canonical Data Models

### 5.1 DownloadJob
1. `id`, `createdAt`, `urls`
2. `appMode` (`casual`, `pro`)
3. `preset` (`best`, `mp4Compatible`, `audioOnly`, `smallFile`)
4. `playlistMode` (`single`, `full`, `range`)
5. `playlistStart`, `playlistEnd`
6. `siteSnapshot` (`extractorKey`, `domain`, `capabilities`, `confidence`)
7. `auth` config (secure refs only)
8. `output` config (folder/template/conflict/recipe)
9. `network` config (proxy/rate/retries/timeouts/fragments/downloader)
10. `lifecycleState`
11. `attemptCount`, `lastError`, `finalPath`
12. `expectedFileName`, `partialPaths`, `workingDirectory`
13. `bandwidthLimitKBps`, `connectionsCount`, `rememberOnResume`, `resumeEnabled`
14. `lastProgress` (`percent`, `downloadedBytes`, `totalBytes`, `speedBps`, `etaSec`, `updatedAt`)
15. `lastRun` (`startedAt`, `endedAt`, `exitCode`, `wasUserPaused`)

### 5.2 Capability model
1. `hasFormats`
2. `hasSubtitles`
3. `hasAutoCaptions`
4. `hasChapters`
5. `hasThumbnails`
6. `hasMetadata`
7. `isPlaylistDetected`
8. `isLive`
9. `authLikelyRequired`
10. `confidence` (`high`, `medium`, `unknown`)

### 5.3 Safety policy model
1. `SafetyMode` (`off`, `balanced`, `strictAllowlistOnly`)
2. `allowDomains`, `denyDomains`
3. `denyExtractorKeys`
4. `keywordRules`
5. `blockGenericUnlessAllowlisted`
6. `PolicyDecision` (`allow`, `warn`, `block`) with reason code

### 5.4 Classic details/settings model extensions
1. `SettingsModel` adds:
   - `bandwidthLimitKBps` (`Int`, `0` means unlimited)
   - `rememberOnResume` (`Bool`)
   - `showCompletionDialog` (`Bool`)
   - `connectionsCount` (`Int`, default `8`)
2. UI-facing details view model contract:
   - `status`, `percent`, `downloadedBytes`, `totalBytes`, `speed`, `eta`
   - `fileSizeDisplay`, `fileName`, `finalFilePath`, `resumable`
   - `connectionsCount`, `segments`, `connectionRows`
   - commands: `pause`, `resume`, `cancel`, `applyOptions`, `applyConnections`, `openFile`, `openFolder`

---

## 6) UI Contract (Wireframe-Level)

## 6.1 Downloads
1. Top bar:
   - `New Download`
   - `Paste URL(s)`
   - `Add to Queue`
   - `Clear`
   - `Mode: Casual | Pro`
2. New Download modal:
   - `URL:` label
   - URL input text field
   - `Download` / `Cancel` buttons
3. Site card (after preflight):
   - `Detected Site`
   - `Domain`
   - content type
   - capability chips
4. Quick preset section:
   - `Best Quality`
   - `MP4 Compatible`
   - `Audio Only`
   - `Small File` (optional)
5. Conditional sections (capability-driven):
   - `Playlist`
   - `Format`
   - `Subtitles`
   - `Chapters`
   - `Metadata & Artwork`
   - `Live`
   - `Authentication`
   - `Network`
6. Output section (always):
   - `Save to Folder`
   - `File Name Preview`
   - `Safe Filenames`
   - `Resume Partial Downloads`
   - `Overwrite Policy: Ask / Skip / Overwrite`
7. Queue pane:
   - header: `Start All`, `Cancel All`, `Clear Completed`, `Max Concurrent Downloads` (Pro)
   - row actions: `Start`, `Pause/Resume`, `Cancel`, `Retry`, `Reveal in Finder`, `Details`
8. Details sheet (single reusable presenter):
   - tabs: `Download`, `Options`, `Connections`
   - Download tab fields:
     - URL (clickable), status, file size, downloaded bytes + percent, bandwidth, remaining time, resumable
     - large progress bar + `Segments: N` visualization
     - primary actions: `Pause/Resume`, `Cancel`
   - Options tab:
     - `Limit Bandwidth to [ ] KB/sec` + `Apply`
     - `Remember on Resume`
     - `Show Completion Dialog`
   - Connections tab:
     - connection rows with synthesized statuses (`Receiving...`, `SSL Handshaking...`, `Waiting...`)
     - `Connections [N]` control + `Apply`
     - `Remember on Resume`
9. Completion dialog:
   - title `Download Completed`
   - displays filename + size
   - actions `Open Folder`, `Open`, `Close`

## 6.2 Library / History
1. Search + filters (`Status`, `Site`, `Date`)
2. Row actions:
   - `Reveal in Finder`
   - `Redownload`
   - `Copy Command`
   - `View Details`

## 6.3 Sites & Profiles
1. `Supported Sites` browser with search/favorite
2. `Site Profiles` editor:
   - default preset
   - default playlist behavior
   - default subtitle/network preferences

## 6.4 Safety
1. `Safety Mode`: Off / Balanced / Strict
2. Rules editors:
   - blocked domains
   - allowed domains
   - blocked extractors
   - keywords
3. Strict options:
   - `Block Generic Extraction Unless Allowed`
4. Overrides:
   - `Require PIN for Strict Overrides`
   - `Set/Change PIN`
   - `View Safety Log`

## 6.5 Settings
1. General defaults
2. Startup/login behavior
3. Notification controls
4. Update cadence controls

## 6.6 Diagnostics
1. Runtime versions and paths
2. `Run Self-Test`
3. `Copy Diagnostics Bundle`
4. `Copy Exact Command`
5. Log viewer with redaction-safe output

---

## 7) yt-dlp Flag Profiles

## 7.1 Default profile (always-on baseline)
1. `--js-runtimes node`
2. `--remote-components ejs:github`
3. `--ffmpeg-location <resolved-bin-dir>`
4. `--newline --progress --no-color`
5. `--progress-template "download:dl=%(progress.downloaded_bytes)s:tot=%(progress.total_bytes)s:eta=%(progress.eta)s:spd=%(progress.speed)s:pc=%(progress._percent_str)s"`
6. `--progress-template "postprocess:pp=%(progress.status)s:pc=%(progress._percent_str)s"`
7. `--progress-template "retry:rt=%(progress.status)s"`
8. `--print "before_dl:ID=%(id)s"`
9. `--print "before_dl:TITLE=%(title)s"`
10. `--print "after_move:FILE=%(filepath)s"`
11. `--continue`
12. `--retries 10 --fragment-retries 10 --retry-sleep 1:5:2`
13. `--socket-timeout 20 --concurrent-fragments 4`
14. `--windows-filenames --no-mtime`
15. `--merge-output-format mp4`
16. `--embed-metadata --embed-thumbnail`

## 7.2 YouTube profile
1. Default profile plus:
   - `--retries 20 --fragment-retries 20`
   - `--socket-timeout 30`
   - `--concurrent-fragments 6`
   - `--throttled-rate 100K`

## 7.3 Power profile (optional aria2c)
1. Base profile plus:
   - `--downloader aria2c`
   - `--downloader-args "aria2c:-x16 -s16 -k1M --file-allocation=none"`

## 7.4 Classic manager runtime mappings
1. Bandwidth option:
   - `bandwidthLimitKBps > 0` maps to `--limit-rate <value>K`
2. Connections option:
   - `connectionsCount` maps to downloader concurrency/fragments and `Segments: N` UI
3. Resume option:
   - resumable flows always include `--continue`
4. Process environment:
   - absolute binary paths and PATH prepending remain mandatory for yt-dlp/ffmpeg/node discoverability

---

## 8) Safety Policy Engine Design
1. Normalize URL host and punycode before checks.
2. Resolve redirects and re-check final domain.
3. Evaluate in order:
   - strict allowlist gate
   - explicit deny domains
   - denied extractor keys
   - heuristic rules
   - generic extractor strict gate
4. Emit `PolicyDecision` with:
   - action (`allow`, `warn`, `block`)
   - reason code
   - matched rule
   - confidence
5. Audit every `block` and override.
6. Re-evaluate policy at execution gate before process spawn.

---

## 9) Release Roadmap

### V1 Core (must ship)
1. Secure engine updater + runtime mutation lock + EJS trust rotation fail-closed policy
2. Durable queue and lifecycle states
3. Site preflight + capability-driven UI visibility
4. Playlist single/full/range with strict validator
5. Safety baseline (Balanced default + Strict + PIN + audit)
6. Parseable progress architecture and ffmpeg progress parsing
7. Safe cancel escalation + resume semantics
8. History + diagnostics + redaction baseline
9. App update vs engine update split UI
10. Managed dependency updater (ffmpeg/ffprobe/node + optional tools) with rollback
11. Classic download manager UX:
   - New Download modal
   - Details tabs (Download/Options/Connections)
   - Pause/Resume + completion dialog
   - JSON sidecar persistence for details/resume continuity

### V1.1 Pro
1. Format inspector and advanced format selection
2. Adaptive aria2 profiles and fallback
3. Per-site profile editing
4. Advanced auth/network headers and policy views
5. Extended diagnostics and live log workflows

### V2 Extras
1. Scheduler and queue templates (implemented)
2. Supported-sites browser health hints (implemented)
3. Enterprise policy bundle export/import (implemented)
4. Advanced library tooling (implemented)

---

## 10) Complete Acceptance Criteria
Canonical AC pack (index + traceability):
`YTDownloaderBar/docs/acceptance-criteria-pack.md`

1. App runs as direct-distribution universal build.
2. yt-dlp executes from Application Support path.
3. Bundled ffmpeg/ffprobe/node resolve by absolute path.
4. Engine update authenticity is verified before promotion.
5. Engine update is atomic and rollback-safe.
6. Quarantine removal and execute bit are enforced.
7. Engine apply/check is blocked during active jobs.
8. Parseable progress/event lines are emitted on every run.
9. Progress parser handles chunk splits and out-of-order events.
10. Cancel follows SIGINT -> SIGTERM -> SIGKILL policy.
11. `Cancel` keeps partials for resume.
12. `Remove` clears partials and queue entry.
13. Preflight runs for every input URL before queue execution.
14. Preflight failures produce conservative unknown-capability UX.
15. Site card fields populate correctly when available.
16. Unsupported controls are hidden by capability rules.
17. Casual mode only shows minimal controls.
18. Pro mode unlocks advanced controls with capability gating.
19. Presets map to deterministic command outputs.
20. Playlist single maps to `--no-playlist`.
21. Playlist full maps to `--yes-playlist`.
22. Playlist range maps to validated inclusive `X-Z`.
23. Invalid playlist ranges show explicit error text.
24. Queue persists and restores pending jobs after restart.
25. Queue state includes `fetchingInfo` and `blocked`.
26. Queue row actions function per item.
27. Queue global actions function reliably.
28. History supports search/filter/details.
29. Redownload reconstructs safe command/job settings.
30. Safety default mode is Balanced.
31. Strict mode enforces allowlist-only.
32. Strict mode denies generic extraction unless allowlisted.
33. Safety checks include redirected final domain and extractor key.
34. PIN gate required for strict overrides.
35. PIN lockout and cooldown policy enforce correctly.
36. Safety decisions are explainable in UI.
37. Safety blocks and overrides are audit logged.
38. Cookie modes work with secure storage handling.
39. Logs/support bundles/copy-command are redacted.
40. Diagnostics show versions, paths, logs, and self-test outcomes.
41. Telemetry remains opt-in and local-only.
42. App update and engine update surfaces are separated and clear.
43. All V1 Core unit/integration/UI tests pass.
44. Concurrency defaults and bounds are enforced at runtime and restore.
45. `Ask` overwrite policy resolves atomically and never silently overwrites.
46. EJS trust host/key rotation is fail-closed and user-actionable.
47. Managed dependency updater verifies and atomically promotes ffmpeg/ffprobe/node updates with rollback.
48. Dependency updates never mutate app bundle resources and fall back to bundled tools on managed-runtime failure.
49. `New Download` modal uses exact controls (`URL:`, text field, `Download`, `Cancel`).
50. Per-item Details sheet renders tabs `Download`, `Options`, `Connections`.
51. Details title shows `"{percent}%  {filename}"` while downloading and `"Paused - {filename}"` when paused.
52. Pause action issues SIGINT and persists paused state without deleting partials.
53. Resume action uses resumable check (`resumeEnabled + wasUserPaused + partial exists`) before continuing.
54. Cancel keeps partials; `Remove & Delete Partial Files` removes artifacts and queue entry.
55. `Show Completion Dialog` setting controls completion prompt display and actions.
56. Options tab persists bandwidth/connectivity preferences and remember-on-resume behavior.
57. Connections tab shows `N` rows and state approximations (`Receiving...`, `SSL Handshaking...`, `Waiting...`).
58. JSON sidecar persistence restores paused jobs and details state after restart.

---

## 11) Test Program

Canonical detailed test architecture is maintained in:
`YTDownloaderBar/docs/test-comprehensive-plan.md`

### Unit tests
1. Capability derivation and fallback confidence
2. Playlist range validator
3. Safety policy engine decisions and reason codes
4. PIN lockout/TTL
5. Command builder profiles and flag sets
6. Redaction pipeline
7. Engine manifest verification
8. Queue transition validation
9. Resumable inference logic with partial path + pause intent combinations
10. Settings persistence for bandwidth/remember-on-resume/completion-dialog/connections-count
11. Playlist mode emitter assertions for single/full/range under classic manager controls

### Integration tests
1. Preflight -> queue -> run flow
2. Parser correctness with split/out-of-order output
3. Cancel escalation behavior
4. Resume after cancel
5. Engine update lock during active queue
6. Rollback on failed engine health check
7. Strict safety bypass resistance (redirect/generic extractor)
8. Pause -> persisted paused state -> resume continuation path
9. Cancel escalation coverage with fake process asserting SIGINT -> SIGTERM -> SIGKILL progression
10. Sidecar JSON save/restore parity with SQLite queue state

### UI tests
1. Sidebar section navigation
2. Casual/Pro visibility contract
3. Playlist mode UI and validation errors
4. Safety mode and PIN override flow
5. Diagnostics redaction and export behavior
6. New Download modal controls and submission flow
7. Details tabs visibility and pause/resume/cancel controls
8. Completion dialog actions (`Open Folder`, `Open`, `Close`) when enabled

### Verification commands
1. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcodegen`
2. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests`
3. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests`
4. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS'`
5. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests -enableCodeCoverage YES -resultBundlePath build/PR-Tests.xcresult`
6. `cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar" && xcrun xccov view --report --json build/PR-Tests.xcresult > build/coverage-report.json && python3 scripts/check_coverage.py --input build/coverage-report.json --threshold-core 80 --threshold-module-default 85`

---

## 12) Immediate Execution Order
1. `engine-update-security`
2. `queue-state-and-cancel-contract`
3. `classic-manager-ui-pause-resume-and-json-sidecar`
4. `site-preflight-and-capability-ui`
5. `safety-engine-and-pin`
6. `history-sites-diagnostics-shell`
7. `pro-features-and-adaptive-network`
8. `test-expansion-and-release-gates`
