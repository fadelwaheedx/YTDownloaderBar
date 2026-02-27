# Test Risk Matrix

Run date: 2026-02-11  
Scenario source: `REAL_DATA_80_SCENARIOS.md`  
Execution mapping baseline: `SCENARIO_EXECUTION_MATRIX.md`

Scoring formula: `score = impact (1-5) x likelihood (1-5)`

| Risk area | Impact | Likelihood | Score | Mapped scenario IDs | Status | Owner |
|---|---:|---:|---:|---|---|---|
| Dependency install/onboarding correctness | 5 | 3 | 15 | `S01-S11` | Mixed (`automated` + `manual`), no failures recorded | QA |
| URL parsing, dedupe, invalid-token handling | 5 | 3 | 15 | `S12-S16,S68-S70` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Adult-site blocking and safe-control filtering | 5 | 4 | 20 | `S71,S72` | `S71` pass, `S72` pass (deterministic cookies-file remediation) | QA + Product |
| Command builder (media/preset/auth/output) | 4 | 3 | 12 | `S17-S37,S49,S50,S73-S76` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Runner lifecycle, queue, cancel, persistence | 5 | 3 | 15 | `S38-S40,S77` | Automated pass | QA |
| SwiftUI architecture and accessibility identifiers | 4 | 2 | 8 | `S41-S48` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Real-data extractor/link robustness | 4 | 3 | 12 | `S51-S67,S78` | Manual (hybrid evidence), no failures recorded | QA |
| Release/readiness command-surface validation | 4 | 2 | 8 | `S79,S80` | Automated pass | QA |

## Open Issues

- No release-blocking scenario gaps are currently open in this matrix snapshot.

## Downloader Edge-Case Risk Contract

Status normalization contract:
- Allowed status values are exactly: `PASS`, `FAIL`, `WAIVED`.
- `PASS` requires `Due (UTC)` to be `-`.
- `FAIL` and `WAIVED` require `Due (UTC)` in UTC format: `YYYY-MM-DDTHH:MM:SSZ`.

Closure-rule contract:
- `PASS` rows must start with `PASS STAYS CLOSED WHEN:`
- `WAIVED` rows must start with `WAIVER CLOSES WHEN:`
- `FAIL` rows must start with `FAIL CLOSES WHEN:`

| Edge Case | Evidence Source | Status | Mitigation | Owner | Due (UTC) | Closure Rule |
|---|---|---|---|---|---|---|
| huge playlists | `docs/acceptance-criteria-pack.md` playlist and queue criteria; queue scheduler tests | WAIVED | Add deterministic long-playlist stress run to release checklist and capture artifact path in `test-run-report.md`. | QA | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Deterministic long-playlist stress lane passes and artifact path is published in `docs/test-run-report.md`. |
| unknown totals | `docs/acceptance-criteria-pack.md` progress acceptance; runner lifecycle tests | WAIVED | Add explicit unknown-total progress parser regression case with artifact evidence. | QA | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Unknown-total progress parser regression executes in release lane with archived transcript evidence. |
| live streams | `docs/acceptance-criteria-pack.md` live behavior criteria; scenario pack (`S51-S67`) | WAIVED | Add repeatable live-stream smoke lane with deterministic pass/fail transcript. | QA | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Live-stream smoke lane is deterministic and latest transcript records explicit PASS decision. |
| auth-required content | `docs/scenario-results.csv` auth scenario coverage (`S72`) and related report evidence | PASS | Maintain auth scenario in deterministic matrix and block release if it regresses to blocked. | QA + Product | - | PASS STAYS CLOSED WHEN: `S72` remains non-blocked in `docs/scenario-results.csv` and release report shows no auth regression. |
| redirects/shorteners | `docs/acceptance-criteria-pack.md` shortener redirect criteria; safety policy tests | PASS | Keep redirect safety checks in parser/safety suites and monitor for new shortener domains. | QA | - | PASS STAYS CLOSED WHEN: Redirect safety suite stays green and new shortener domains are triaged into policy tests before release cut. |
| update mid-download | `docs/test-comprehensive-plan.md` updater/active queue criteria | WAIVED | Add dedicated integration test proving update deferral/blocking during active jobs. | QA + Engineering | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Integration test proves updater defers while jobs are active and publishes reproducible run evidence. |
| disk full | `docs/acceptance-criteria-pack.md` failure/recovery criteria | WAIVED | Add deterministic disk-capacity fault injection lane and capture recovery evidence. | QA + Engineering | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Disk-capacity fault injection lane validates recovery path and artifacts are attached to release evidence. |
| permission failures | `docs/acceptance-criteria-pack.md` permission and secure-fallback criteria | WAIVED | Add explicit permission-denial integration lane for output/cookie/keychain paths. | QA + Engineering | 2026-03-15T00:00:00Z | WAIVER CLOSES WHEN: Permission-denial integration lane passes for output/cookie/keychain paths with redacted logs archived. |

## Standards Traceability (critical/high rows)

- Apple HIG + macOS functional expectations
- ISO/IEC/IEEE 29119 (test process discipline)
- ISO/IEC 25010 (functional suitability/reliability)
- WCAG 2.2 / EN 301 549 (functional accessibility expectations)
