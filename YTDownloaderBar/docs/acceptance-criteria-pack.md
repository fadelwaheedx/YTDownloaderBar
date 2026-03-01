# Acceptance Criteria Pack - YTDownloaderBar

Canonical source plan:
`/Users/fadelwaheed/Desktop/untitled folder/PLANS.md`

## A) Acceptance Criteria Index (by Epic -> Feature -> AC IDs)

## Epic E1: Platform, Runtime, and Navigation
1. Direct-distribution universal app baseline: `AC-001`
2. Runtime binary model (managed yt-dlp + bundled ffmpeg/ffprobe/deno): `AC-002`
3. App shell navigation sections: `AC-003`
4. Casual/Pro mode contract and persistence: `AC-004`

## Epic E2: Preflight and Site-Aware Capability UX
1. URL preflight invocation + parse: `AC-005`
2. Capability confidence and fallback: `AC-006`
3. Site-aware UI visibility + site card: `AC-007`

## Epic E3: Command Profiles, Progress, and Event Parsing
1. Default profile flags: `AC-008`
2. YouTube and Power profiles: `AC-009`
3. Progress prefix parsing: `AC-010`
4. Metadata print events: `AC-011`

## Epic E4: Playlist, Queue, and Cancellation
1. Playlist single/full mapping: `AC-012`
2. Playlist range validation (X..Z): `AC-013`
3. Queue lifecycle states and transitions: `AC-014`
4. Queue persistence and restore: `AC-015`
5. Queue concurrency and controls: `AC-016`
6. Signal escalation cancellation: `AC-017`
7. Cancel vs Remove semantics: `AC-018`

## Epic E5: Safety Policy (Adult Blocking)
1. Safety mode defaults and behavior: `AC-019`
2. Three-gate policy enforcement + redirect handling: `AC-020`
3. Strict generic extractor deny rule: `AC-021`
4. PIN overrides, lockout, TTL: `AC-022`
5. Explainable decisions and audit log: `AC-023`

## Epic E6: Updater and Runtime Security
1. App updates vs engine updates separation: `AC-024`
2. Verify/apply/rollback/version validation: `AC-025`
3. Quarantine removal + execute bit handling: `AC-026`
4. Runtime mutation lock during active downloads: `AC-027`
5. EJS trust policy fail-closed behavior: `AC-028`

## Epic E7: Cookies, Privacy, Diagnostics
1. Cookies from browser + cookies.txt import: `AC-029`
2. Redaction across logs/command/bundle: `AC-030`
3. Diagnostics panel + bundle size/retention: `AC-031`
4. Telemetry local-only opt-in: `AC-032`

## Epic E8: History, Sites/Profiles, Pro and Extras
1. Library/history actions: `AC-033`
2. Site profiles + supported sites browser: `AC-034`
3. Pro format inspector + advanced network/auth: `AC-035`
4. Adaptive aria2 fallback: `AC-036`
5. V2 extras scope separation: `AC-037`

## Epic E9: Operational Guardrails (resolved from previous MR items)
1. Explicit concurrency bounds/defaults: `AC-038`
2. Atomic Ask-overwrite conflict behavior: `AC-039`
3. EJS trust host/key rotation operations: `AC-040`
4. Managed dependency updater verification/rollback: `AC-041`
5. Non-bundle dependency mutation + fallback behavior: `AC-042`

---

## B) Traceability Matrix

| AC ID | Feature | Release | UI Location | Module/Class | yt-dlp Flags | Dependencies | Priority |
|---|---|---|---|---|---|---|---|
| AC-001 | Direct distribution baseline | V1 Core | Settings > About | AppShellView | N/A | notarization | P0 |
| AC-002 | Runtime binary model | V1 Core | Diagnostics > Runtime | DependencyRuntimeManager | `--ffmpeg-location`, `--js-runtimes deno` | yt-dlp, ffmpeg, ffprobe, deno | P0 |
| AC-003 | Navigation shell sections | V1 Core | Sidebar root | AppShellView | N/A | SwiftUI | P0 |
| AC-004 | Casual/Pro mode contract | V1 Core | Downloads top bar | AppViewModel, UIStateModels | N/A | N/A | P0 |
| AC-005 | Preflight command + parse | V1 Core | Downloads > Add to Queue | SitePreflightService | `--dump-single-json --skip-download --no-color --no-warnings` | yt-dlp | P0 |
| AC-006 | Capability fallback policy | V1 Core | Downloads > site card fallback | SiteCapabilityDeriver | N/A | N/A | P0 |
| AC-007 | Site-aware section gating | V1 Core | Downloads conditional panels | DownloadsTabView | N/A | N/A | P0 |
| AC-008 | Default profile flags | V1 Core | Downloads > Preset | CommandBuilder | progress templates + prints | yt-dlp | P0 |
| AC-009 | YouTube/Power profiles | V1.1 Pro | Downloads > Network | CommandBuilder | `--remote-components ejs:github`, aria2 flags | yt-dlp, deno, aria2c | P1 |
| AC-010 | Progress parser | V1 Core | Queue rows | ProgressEventParser | `--progress-template ...` | yt-dlp, ffmpeg | P0 |
| AC-011 | Metadata print events | V1 Core | Queue details | ProgressEventParser, QueueScheduler | `--print before_dl:*`, `--print after_move:*` | yt-dlp | P0 |
| AC-012 | Playlist single/full mapping | V1 Core | Downloads > Playlist | PlaylistValidator, CommandBuilder | `--no-playlist`, `--yes-playlist` | yt-dlp | P0 |
| AC-013 | Playlist range mapping | V1 Core | Downloads > Playlist range | PlaylistValidator | `--playlist-items X-Z` | yt-dlp | P0 |
| AC-014 | Queue lifecycle | V1 Core | Queue list | QueueScheduler, DownloadJobStore | N/A | sqlite3 | P0 |
| AC-015 | Queue restore | V1 Core | App launch queue restore | QueueScheduler, DownloadJobStore | N/A | sqlite3 | P0 |
| AC-016 | Queue controls | V1 Core | Queue header/row actions | QueueScheduler | N/A | N/A | P0 |
| AC-017 | Cancel escalation | V1 Core | Queue row cancel | Runner | N/A (signals) | POSIX | P0 |
| AC-018 | Cancel vs Remove behavior | V1 Core | Queue row actions | QueueScheduler, FileManagerService | `--continue` | filesystem | P0 |
| AC-019 | Safety mode defaults | V1 Core | Safety tab mode picker | SafetyPolicyEngine | N/A | policy storage | P0 |
| AC-020 | Three-gate policy | V1 Core | input/preflight/run gates | SafetyPolicyEngine | preflight flags | yt-dlp | P0 |
| AC-021 | Generic extractor strict block | V1 Core | Safety strict options | SafetyPolicyEngine | extractor controls | yt-dlp | P0 |
| AC-022 | PIN lockout/TTL | V1 Core | Safety > PIN controls | PINService | N/A | secure storage | P0 |
| AC-023 | Explainable decision + audit | V1 Core | Safety log | SafetyAuditStore | N/A | sqlite3 | P0 |
| AC-024 | App vs engine updater split | V1 Core | Settings > Updates | AppUpdateService, EngineUpdateService | N/A | Sparkle | P0 |
| AC-025 | Verify/apply/rollback | V1 Core | Settings > Engine update | EngineInstallCoordinator, EngineManifestVerifier | `--version`, `--simulate` | yt-dlp | P0 |
| AC-026 | Quarantine + exec bit | V1 Core | Engine status details | EngineInstallCoordinator | N/A | xattr/chmod | P0 |
| AC-027 | Runtime mutation lock | V1 Core | Engine update action | RuntimeMutationLock | N/A | N/A | P0 |
| AC-028 | EJS fail-closed | V1 Core | Downloads + Diagnostics | EJSComponentPolicy | `--remote-components ejs:github` | yt-dlp,deno | P0 |
| AC-029 | Cookie workflows | V1.1 Pro | Downloads > Authentication | CookieManager | `--cookies-from-browser`, `--cookies` | Keychain | P1 |
| AC-030 | Redaction pipeline | V1 Core | Diagnostics/copy command | LogRedactor | N/A | filesystem | P0 |
| AC-031 | Diagnostics bundle | V1 Core | Diagnostics tab | DiagnosticsBundler | N/A | filesystem | P0 |
| AC-032 | Telemetry local opt-in | V1 Core | Settings > Telemetry | AppViewModel | N/A | sqlite3 | P1 |
| AC-033 | History behaviors | V1 Core | Library/History tab | LibraryHistoryView, RecentJobsStore | N/A | sqlite3/filesystem | P0 |
| AC-034 | Sites/profiles | V1.1 Pro | Sites & Profiles tab | SiteProfileStore | N/A | local DB | P1 |
| AC-035 | Pro advanced controls | V1.1 Pro | Downloads Pro sections | CommandBuilder, FormatInspector | `-F`, `-f`, `-S`, network/auth flags | yt-dlp | P1 |
| AC-036 | Adaptive aria2 fallback | V1.1 Pro | Downloads > Network | QueueScheduler, CommandBuilder | aria2 downloader flags | aria2c | P1 |
| AC-037 | V2 extras separation | V2 Extras | Advanced/Safety/Library tabs | QueuePlanningStore, SafetyPolicyBundleService, AppViewModel | N/A | filesystem | P2 |
| AC-038 | Concurrency bounds/defaults | V1 Core | Settings + Queue header | QueueScheduler, SettingsStore | N/A | N/A | P0 |
| AC-039 | Atomic Ask overwrite | V1 Core | Downloads > Output policy | FileManagerService, QueueScheduler | overwrite flags as selected | filesystem | P0 |
| AC-040 | EJS trust rotation ops | V1 Core | Settings/Diagnostics trust panel | EJSComponentPolicy, DependencyUpdateService | `--remote-components ejs:github` | yt-dlp,deno | P0 |
| AC-041 | Managed dependency updater verify/rollback | V1 Core | Settings > Updates > Dependencies | DependencyUpdateService, EngineManifestVerifier | N/A | ffmpeg, ffprobe, deno, aria2c(opt), AtomicParsley(opt) | P0 |
| AC-042 | Dependency mutation boundaries and fallback | V1 Core | Diagnostics > Runtime source details | DependencyRuntimeManager, RuntimeMutationLock | N/A | filesystem | P0 |

---

## C) Acceptance Criteria Details

### AC-001
- Title: Direct-distribution universal app baseline
- Preconditions: Release build exists.
- Given: app is installed on Intel and Apple Silicon macOS.
- When: user opens About > Distribution.
- Then: app shows direct-distribution status and runs without MAS-only assumptions.
- Edge Cases: missing notarization ticket blocks launch; show actionable error.
- Failure Modes & Recovery: startup guard reports signing/notarization mismatch and links diagnostics.
- Telemetry/Logs: log build channel and platform only.
- Dedup Notes: deduplicated from repeated "direct-only" requirements.

### AC-002
- Title: Runtime binary resolution contract
- Preconditions: bundled `ffmpeg`, `ffprobe`, `deno` exist; managed yt-dlp path configured.
- Given: app starts with clean Application Support.
- When: diagnostics self-check runs.
- Then: managed yt-dlp path is selected and bundled binaries resolve via absolute paths.
- Edge Cases: managed binary missing; fallback to bootstrap installer path.
- Failure Modes & Recovery: mark runtime unhealthy and show fix-it action.
- Telemetry/Logs: log paths, versions; redact home username path segments in exports.
- Dedup Notes: merged repeated dependency packaging notes.

### AC-003
- Title: App shell navigation sections
- Preconditions: app first launch complete.
- Given: main window opens.
- When: user views sidebar.
- Then: sections exist: Downloads, Library/History, Sites & Profiles, Safety, Settings, Diagnostics (Pro).
- Edge Cases: Casual mode hides Diagnostics entry.
- Failure Modes & Recovery: if section unavailable, show placeholder with reason.
- Telemetry/Logs: log last selected section.
- Dedup Notes: merged duplicate navigation specs.

### AC-004
- Title: Casual/Pro mode persistence
- Preconditions: settings store initialized.
- Given: user selects mode at Downloads top bar.
- When: app restarts.
- Then: selected mode persists and section visibility follows mode policy.
- Edge Cases: corrupted stored value falls back to Casual.
- Failure Modes & Recovery: reset mode to default and notify once.
- Telemetry/Logs: log mode change event only.
- Dedup Notes: merged repeated "Simple vs Pro" requests.

### AC-005
- Title: URL preflight invocation and parse
- Preconditions: yt-dlp executable healthy.
- Given: one or more URLs entered.
- When: Add to Queue pressed.
- Then: preflight runs with `--dump-single-json --skip-download --no-color --no-warnings` per URL.
- Edge Cases: malformed JSON returns unknown capability.
- Failure Modes & Recovery: parse errors do not crash; queue item marked `fetchingInfo failed` with retry.
- Telemetry/Logs: store sanitized preflight stderr tail.
- Dedup Notes: merged duplicate preflight command requirements.

### AC-006
- Title: Capability confidence fallback
- Preconditions: preflight result available.
- Given: sparse metadata or preflight failure.
- When: capability derivation runs.
- Then: confidence becomes `unknown`; Casual shows safe minimal controls only.
- Edge Cases: partial fields available; mark `medium` and show only proven features.
- Failure Modes & Recovery: manual Pro overrides allowed with warning banner.
- Telemetry/Logs: log confidence class only.
- Dedup Notes: deduplicated from site-aware fallback notes.

### AC-007
- Title: Site-aware UI visibility
- Preconditions: capability object exists.
- Given: URL-specific capabilities detected.
- When: Downloads panel renders.
- Then: unsupported sections are hidden (not disabled); supported chips shown on site card.
- Edge Cases: playlist/live toggles appear only when detected.
- Failure Modes & Recovery: fallback to preset-only UI if capability object missing.
- Telemetry/Logs: log hidden section keys for debug mode.
- Dedup Notes: merged repeated "show only supported features" requirements.

### AC-008
- Title: Default profile deterministic flags
- Preconditions: preset = Default.
- Given: user starts download.
- When: command builds.
- Then: builder includes parseable progress templates, print events, resume/retries, and ffmpeg location flags.
- Edge Cases: duplicate flags are normalized once.
- Failure Modes & Recovery: builder validation rejects invalid argument sequence.
- Telemetry/Logs: store redacted final command preview.
- Dedup Notes: merged repeated "always-on flags" lists.

### AC-009
- Title: YouTube and Power profiles
- Preconditions: profile selection available.
- Given: user selects YouTube or Power preset.
- When: command builds.
- Then: YouTube adds resilient retry/throttle defaults; Power adds aria2 flags only when aria2c exists.
- Edge Cases: aria2 missing hides Power toggle.
- Failure Modes & Recovery: fallback to YouTube profile when aria2 unavailable.
- Telemetry/Logs: record selected profile key only.
- Dedup Notes: merged repeated profile blocks.

### AC-010
- Title: Progress prefix parser
- Preconditions: runner streams merged stdout/stderr.
- Given: lines with `download:`, `postprocess:`, `retry:`.
- When: parser receives partial/out-of-order chunks.
- Then: parser emits normalized progress events without crashing.
- Edge Cases: unknown keys retained as raw event.
- Failure Modes & Recovery: parse errors increment counter and continue.
- Telemetry/Logs: store parser error counts, not raw secrets.
- Dedup Notes: merged repeated parser resilience notes.

### AC-011
- Title: Metadata print event parsing
- Preconditions: command includes `before_dl:*` and `after_move:*` prints.
- Given: runner emits these lines.
- When: parser handles event stream.
- Then: job metadata/final filepath update deterministically.
- Edge Cases: multiple `after_move` events keep last successful path.
- Failure Modes & Recovery: missing events do not block completion if exit success.
- Telemetry/Logs: log event type counts.
- Dedup Notes: merged duplicate event-prefix specs.

### AC-012
- Title: Playlist single/full mode mapping
- Preconditions: playlist mode selector visible.
- Given: mode = single or full.
- When: command builds.
- Then: single emits `--no-playlist`; full emits `--yes-playlist`.
- Edge Cases: non-playlist URLs ignore full gracefully.
- Failure Modes & Recovery: invalid mode falls back to single.
- Telemetry/Logs: store selected playlist mode.
- Dedup Notes: merged duplicated playlist mapping requests.

### AC-013
- Title: Playlist range validation and mapping
- Preconditions: mode = range.
- Given: user enters From X and To Z.
- When: validator runs.
- Then: requires integers, X>=1, Z>=X; emits `--playlist-items X-Z`.
- Edge Cases: non-numeric input shows inline validation.
- Failure Modes & Recovery: prevent start until corrected.
- Telemetry/Logs: log validation failure code only.
- Dedup Notes: merged repeated X..Z requirements.

### AC-014
- Title: Queue lifecycle states
- Preconditions: queue store initialized.
- Given: job progresses through execution.
- When: scheduler updates state.
- Then: state machine follows queued -> fetchingInfo -> preparing -> downloading -> postprocessing -> completed/failed/canceled/blocked.
- Edge Cases: retries append attempt history.
- Failure Modes & Recovery: invalid transition rejected and logged.
- Telemetry/Logs: store transition events.
- Dedup Notes: merged duplicate queue lifecycle lists.

### AC-015
- Title: Queue persistence and restore
- Preconditions: jobs persisted to sqlite.
- Given: app restarts unexpectedly.
- When: queue restore runs.
- Then: pending/active jobs are reloaded and resumed according to policy.
- Edge Cases: corrupted row skipped with warning.
- Failure Modes & Recovery: store repair path offered in Diagnostics.
- Telemetry/Logs: log restore counts by state.
- Dedup Notes: merged duplicate crash-recovery requirements.

### AC-016
- Title: Queue controls and actions
- Preconditions: queue has items.
- Given: user triggers Start All, Cancel All, Clear Completed, per-item Start/Cancel/Retry/Reveal.
- When: actions execute.
- Then: queue updates consistently and actions apply only to valid states.
- Edge Cases: Cancel All during postprocess waits for safe termination policy.
- Failure Modes & Recovery: disabled controls for invalid state.
- Telemetry/Logs: action events with job IDs.
- Dedup Notes: merged repeated queue controls lists.

### AC-017
- Title: Safe cancellation escalation
- Preconditions: process running.
- Given: user presses Cancel.
- When: cancellation policy executes.
- Then: send SIGINT, wait configured grace, then SIGTERM, then SIGKILL only if still alive.
- Edge Cases: process exits after SIGINT; no further signals.
- Failure Modes & Recovery: stuck process is force-killed and marked canceled-forced.
- Telemetry/Logs: log final signal stage reached.
- Dedup Notes: merged repeated cancellation directives.

### AC-018
- Title: Cancel vs Remove semantics
- Preconditions: job has partial artifacts.
- Given: user chooses Cancel or Remove.
- When: action applies.
- Then: Cancel keeps partial files for resume; Remove deletes partials and clears queue entry.
- Edge Cases: deletion failure reports path-level error.
- Failure Modes & Recovery: retry remove action available.
- Telemetry/Logs: log deleted artifact count, not filenames in telemetry.
- Dedup Notes: deduplicated from resume behavior notes.

### AC-019
- Title: Safety mode defaults
- Preconditions: first launch.
- Given: user has not changed safety settings.
- When: app evaluates policy.
- Then: default mode is Balanced.
- Edge Cases: migrated invalid mode resets to Balanced.
- Failure Modes & Recovery: settings repair event emitted.
- Telemetry/Logs: log mode changes.
- Dedup Notes: merged repeated mode-default statements.

### AC-020
- Title: Three-gate safety enforcement
- Preconditions: safety engine configured.
- Given: URL submitted and later resolved/redirected.
- When: checks run at input, preflight-resolved, and execution gate.
- Then: any blocking decision prevents spawn and shows reason.
- Edge Cases: shortener redirect to blocked host is stopped before download.
- Failure Modes & Recovery: user can request strict override if policy allows.
- Telemetry/Logs: audit each gate decision.
- Dedup Notes: merged repeated defense-in-depth policy requirements.

### AC-021
- Title: Strict generic extractor deny
- Preconditions: mode = strict.
- Given: extractor resolves to generic.
- When: target domain is not allowlisted.
- Then: job is blocked with explicit "generic extractor denied" reason.
- Edge Cases: allowlisted domain may proceed.
- Failure Modes & Recovery: UI offers add-to-allowlist with PIN.
- Telemetry/Logs: audit rule match and mode.
- Dedup Notes: merged strict-mode generic extractor requirements.

### AC-022
- Title: PIN override lockout and TTL
- Preconditions: strict override enabled.
- Given: user enters incorrect PIN repeatedly.
- When: attempts reach 5.
- Then: overrides lock for 15 minutes.
- Edge Cases: successful PIN grants 10-minute override TTL.
- Failure Modes & Recovery: lockout countdown displayed; no silent bypass.
- Telemetry/Logs: audit override attempts and outcomes.
- Dedup Notes: merged repeated PIN policy values.

### AC-023
- Title: Explainable block decisions and audit
- Preconditions: policy returns warn/block.
- Given: user opens blocked item details.
- When: reason panel shown.
- Then: reason code, matched rule, and decision gate are visible.
- Edge Cases: multiple matches show highest-priority reason + linked details.
- Failure Modes & Recovery: missing reason falls back to generic policy block code.
- Telemetry/Logs: audit contains timestamp, decision, rule key.
- Dedup Notes: merged repeated explainability requirements.

### AC-024
- Title: Separate app vs engine updates
- Preconditions: Settings > Updates available.
- Given: user opens updates view.
- When: screen renders.
- Then: App Update status and Engine Update status are distinct and independently actionable.
- Edge Cases: Sparkle unavailable still keeps engine updater usable.
- Failure Modes & Recovery: one updater failure does not block the other UI.
- Telemetry/Logs: separate counters for app and engine update failures.
- Dedup Notes: merged repeated split-update requirements.

### AC-025
- Title: Engine verification/apply/rollback
- Preconditions: update package downloaded to `.new`.
- Given: verifier receives package and manifest.
- When: apply requested.
- Then: checksum/signature verified, install is atomic promote, health checks pass (`--version`, smoke simulate), otherwise rollback to `.prev`.
- Edge Cases: health check timeout triggers rollback.
- Failure Modes & Recovery: rollback failure escalates runtime-unhealthy state.
- Telemetry/Logs: log update result + rollback flag.
- Dedup Notes: merged repeated updater hardening requirements.

### AC-026
- Title: Quarantine removal and execute bit enforcement
- Preconditions: new binary installed.
- Given: file copied into managed engine path.
- When: install coordinator finalizes.
- Then: executable permission set and quarantine attribute removed before health check.
- Edge Cases: xattr not present is non-fatal.
- Failure Modes & Recovery: failed chmod/xattr aborts activation.
- Telemetry/Logs: record file op failure codes.
- Dedup Notes: merged repeated Gatekeeper/quarantine notes.

### AC-027
- Title: Runtime mutation lock with active jobs
- Preconditions: at least one active job.
- Given: user presses engine update/check/apply.
- When: lock evaluates queue.
- Then: mutation is blocked or queued-until-idle; no binary switch during active downloads.
- Edge Cases: active state includes fetchingInfo/preparing/downloading/postprocessing.
- Failure Modes & Recovery: action auto-resumes when queue idle.
- Telemetry/Logs: log blocked-by-active-jobs event.
- Dedup Notes: merged repeated update-during-download restrictions.

### AC-028
- Title: EJS fail-closed runtime policy
- Preconditions: YouTube/EJS path requested.
- Given: EJS component fails trust verification.
- When: run is attempted.
- Then: job start is blocked and user sees actionable message; no insecure fallback.
- Edge Cases: cached verified component can proceed offline.
- Failure Modes & Recovery: prompt app/policy update path.
- Telemetry/Logs: audit trust failure reason code.
- Dedup Notes: merged repeated EJS security constraints.

### AC-029
- Title: Cookie workflows and secure handling
- Preconditions: user opens Authentication section.
- Given: user chooses browser cookies or imports cookies.txt.
- When: job config saved.
- Then: references are stored securely; raw cookie contents are never logged.
- Edge Cases: unsupported browser profile gives clear error.
- Failure Modes & Recovery: invalid cookies.txt rejected with remediation guidance.
- Telemetry/Logs: only cookie mode and source type logged.
- Dedup Notes: merged repeated cookie feature requests.

### AC-030
- Title: Redaction across logs and command outputs
- Preconditions: command/log lines collected.
- Given: sensitive tokens/headers/proxy credentials appear in raw streams.
- When: data is displayed or exported.
- Then: redactor masks secrets consistently in UI, copy-command, and bundles.
- Edge Cases: mixed-case header names still redacted.
- Failure Modes & Recovery: redaction errors block export until sanitized.
- Telemetry/Logs: redaction rule-hit counts only.
- Dedup Notes: merged repeated privacy requirements.

### AC-031
- Title: Diagnostics bundle contract
- Preconditions: diagnostics requested.
- Given: logs and runtime metadata available.
- When: bundle is generated.
- Then: bundle includes sanitized logs, versions, settings snapshot, and last errors; respects size cap and truncation markers.
- Edge Cases: oversized logs truncated with explicit marker.
- Failure Modes & Recovery: partial bundle reports missing artifacts list.
- Telemetry/Logs: record export success/failure and size.
- Dedup Notes: merged repeated support-bundle specs.

### AC-032
- Title: Local-only opt-in telemetry
- Preconditions: telemetry toggle visible.
- Given: default state.
- When: user has not opted in.
- Then: no telemetry events are persisted beyond operational logs; nothing remote-transmitted.
- Edge Cases: opt-in can be revoked and clears future telemetry writes.
- Failure Modes & Recovery: invalid state resets to opt-out.
- Telemetry/Logs: only local counter store.
- Dedup Notes: merged repeated telemetry constraints.

### AC-033
- Title: Library/history actions
- Preconditions: completed/failed jobs exist.
- Given: user opens Library/History.
- When: user searches/filters and runs actions (Reveal, Redownload, Copy Command, Details).
- Then: actions work and reference persisted job metadata.
- Edge Cases: missing output file shows unavailable action state.
- Failure Modes & Recovery: redownload fails fast on invalid archived config.
- Telemetry/Logs: log action type and job ID.
- Dedup Notes: merged repeated history requirements.

### AC-034
- Title: Sites & Profiles management
- Preconditions: Pro mode enabled.
- Given: user opens Sites & Profiles.
- When: edits per-site defaults.
- Then: profile changes persist and apply to new jobs for matching extractor/site.
- Edge Cases: unknown extractor falls back to global defaults.
- Failure Modes & Recovery: invalid profile schema auto-repaired.
- Telemetry/Logs: log profile change keys.
- Dedup Notes: merged duplicate site-profile requirements.

### AC-035
- Title: Pro advanced format/network/auth controls
- Preconditions: Pro mode and capability support.
- Given: user opens advanced panels.
- When: sets format/network/auth options.
- Then: command builder emits matching flags exactly once.
- Edge Cases: unsupported capability hides entire section.
- Failure Modes & Recovery: invalid custom format string blocks start with validation text.
- Telemetry/Logs: record enabled advanced options list.
- Dedup Notes: merged repeated Pro control catalogs.

### AC-036
- Title: Adaptive aria2 fallback
- Preconditions: aria2 installed and Power mode enabled.
- Given: repeated throttle/error signals.
- When: fallback policy triggers.
- Then: connection settings reduce profile step-down automatically.
- Edge Cases: aria2 absent disables adaptive path.
- Failure Modes & Recovery: fallback exhaustion reverts to native downloader and surfaces recommendation.
- Telemetry/Logs: log profile transitions and trigger reasons.
- Dedup Notes: merged repeated aria2 tuning requirements.

### AC-037
- Title: V2 extras separation from core
- Preconditions: queue/safety/history tabs available.
- Given: V2 extras are enabled.
- When: user configures queue templates/schedules, exports/imports policy bundles, and uses advanced history filters/export.
- Then: extras integrate without regressing V1/V1.1 core flows.
- Edge Cases: malformed policy bundle and invalid weekday CSV are rejected safely.
- Failure Modes & Recovery: schedule defers auto-start (keeps queue items queued); failed bundle import leaves active policy unchanged.
- Telemetry/Logs: policy import/export and schedule deferral messages are local-only.
- Dedup Notes: upgraded from roadmap separation note to shipped acceptance target.

### AC-038
- Title: Explicit concurrency defaults and bounds
- Preconditions: queue settings available.
- Given: Casual mode or Pro mode selected.
- When: scheduler computes worker slots.
- Then: Casual fixed at 2 jobs; Pro bounded 1..4 (default 2); fragment concurrency bounded 1..8 (default 4).
- Edge Cases: migrated out-of-range values clamp to bounds.
- Failure Modes & Recovery: invalid persisted config auto-corrected and logged.
- Telemetry/Logs: store effective concurrency values.
- Dedup Notes: resolved from previous `MR-001`.

### AC-039
- Title: Atomic Ask-overwrite behavior
- Preconditions: output policy set to Ask.
- Given: target filename exists or appears during run.
- When: finalize step executes.
- Then: system never silently overwrites; it asks before start and uses safe rename on late conflicts.
- Edge Cases: concurrent external file creation during download.
- Failure Modes & Recovery: safe rename fallback preserves both files.
- Telemetry/Logs: conflict decision events recorded.
- Dedup Notes: resolved from previous `MR-002`.

### AC-040
- Title: EJS trust host/key rotation operations
- Preconditions: trust policy file present and signed.
- Given: host list/key set rotates.
- When: policy refresh runs.
- Then: only signed rotations apply; unknown/expired trust entries fail closed with clear remediation.
- Edge Cases: stale policy + offline environment uses last valid trust snapshot.
- Failure Modes & Recovery: user prompted to update app/policy; no insecure bypass.
- Telemetry/Logs: audit trust-policy version and rotation result.
- Dedup Notes: resolved from previous `MR-003`.

### AC-041
- Title: Managed dependency updater verification and rollback
- Preconditions: dependency package downloaded to managed dependency staging path.
- Given: update requested for ffmpeg/ffprobe/deno (and optional tools when enabled).
- When: verifier checks signed manifest and checksum.
- Then: update promotes atomically only after verification and health checks; rollback executes on failure.
- Edge Cases: optional tool package missing does not block required dependency updates.
- Failure Modes & Recovery: failed update keeps previous working managed dependency version active.
- Telemetry/Logs: update attempt result per dependency and rollback reason code.
- Dedup Notes: added to close dependency-update scope gap.

### AC-042
- Title: Dependency mutation boundary and fallback contract
- Preconditions: bundled and managed dependency candidates are both discoverable.
- Given: managed dependency is missing, unhealthy, or blocked by runtime lock.
- When: runtime resolver selects executable path.
- Then: app never mutates app bundle resources at runtime; resolver falls back to bundled binary safely.
- Edge Cases: active downloads defer dependency apply until idle.
- Failure Modes & Recovery: resolver emits runtime-source status and fix-it action in Diagnostics.
- Telemetry/Logs: runtime source selection (`managed` vs `bundled`) and mutation-lock events.
- Dedup Notes: added to close app-bundle mutation ambiguity.

---

## D) AC-to-Test Linkage

| AC ID | Primary automated coverage linkage |
|---|---|
| AC-001 | UI smoke: `TC-016`; manual release check: notarized launch on Intel/Apple Silicon |
| AC-002 | Integration: `TC-011`, `TC-015`; diagnostics self-test in `AppViewModelInstallStateTests` |
| AC-003 | UI tests: `YTDownloaderBarUITests` navigation smoke + `TC-016` |
| AC-004 | Unit/UI: `AppViewModelInstallStateTests` mode persistence + `TC-016` |
| AC-005 | Unit: `PreflightService` suite + integration `TC-009` |
| AC-006 | Unit: `CapabilitiesBuilder` suite + `TC-002` |
| AC-007 | UI/E2E: `TC-017`, `TC-019` |
| AC-008 | Unit: `CommandBuilderTests` + `TC-003` |
| AC-009 | Unit: `CommandBuilderTests` + integration `TC-010` |
| AC-010 | Unit: `ProgressEventParserTests` + integration `TC-009` |
| AC-011 | Unit: `ProgressEventParserTests` + integration `TC-009` |
| AC-012 | Unit: `PlaylistValidator` + `CommandBuilderTests` (`TC-003`) |
| AC-013 | Unit: `PlaylistValidator` + E2E `TC-018` |
| AC-014 | Unit: `DownloadJobStoreTests` + `AppViewModelInstallStateTests` queue lifecycle |
| AC-015 | Integration: `TC-013` + `AppViewModelInstallStateTests` restore tests |
| AC-016 | UI/Integration: queue control tests in `AppViewModelInstallStateTests` (`TC-016`) |
| AC-017 | Integration: `RunnerIntegrationTests` + `TC-014` |
| AC-018 | Integration: `AppViewModelInstallStateTests` cancel/remove + `TC-014` |
| AC-019 | Unit: `SafetyPolicyEngine` suite + `TC-004` |
| AC-020 | Integration/E2E: `TC-019` |
| AC-021 | Unit: `SafetyPolicyEngine` strict rules + `TC-005` |
| AC-022 | Unit: `PINService` lockout tests + E2E `TC-019` override path |
| AC-023 | Integration: safety audit assertions + `TC-019` |
| AC-024 | Unit/UI: `AppUpdateServiceTests` + settings update UI smoke |
| AC-025 | Unit/Integration: `EngineUpdateServiceTests`, `EngineInstallCoordinatorTests`, `TC-011` |
| AC-026 | Unit/Integration: `EngineInstallCoordinatorTests` (`chmod`/`xattr`) |
| AC-027 | Integration: runtime lock tests + `TC-010` |
| AC-028 | Integration: EJS trust failures + `TC-015` |
| AC-029 | Unit/Integration: `CookieManager` suite + `TC-020` redaction checks |
| AC-030 | Unit: `LogRedactor` suite + `TC-006` |
| AC-031 | Integration/E2E: diagnostics export in `AppViewModelInstallStateTests` + `TC-020` |
| AC-032 | Unit: telemetry opt-in tests in `AppViewModelInstallStateTests` |
| AC-033 | Unit/UI: `RecentJobsStoreTests` + Library smoke cases |
| AC-034 | Unit/Integration: `SiteProfileStore` tests + Sites & Profiles UI smoke |
| AC-035 | Unit: `CommandBuilderTests` + Pro flow `TC-017` |
| AC-036 | Unit/Integration: aria2 adaptive fallback tests + `TC-010` |
| AC-037 | Release guard tests + feature-flag smoke in nightly lane |
| AC-038 | Unit/Integration: settings clamp tests + `TC-008` |
| AC-039 | Integration: output conflict flow + `TC-012` |
| AC-040 | Integration: trust rotation checks + `TC-015` |
| AC-041 | Integration: dependency updater verify/rollback + `TC-011` |
| AC-042 | Integration: runtime resolver fallback + `TC-010`/`TC-013` |
