# Test Risk Matrix

Run date: 2026-02-11  
Scenario source: `REAL_DATA_80_SCENARIOS.md`  
Execution mapping baseline: `SCENARIO_EXECUTION_MATRIX.md`

Scoring formula: `score = impact (1-5) x likelihood (1-5)`

| Risk area | Impact | Likelihood | Score | Mapped scenario IDs | Status | Owner |
|---|---:|---:|---:|---|---|---|
| Dependency install/onboarding correctness | 5 | 3 | 15 | `S01-S11` | Mixed (`automated` + `manual`), no failures recorded | QA |
| URL parsing, dedupe, invalid-token handling | 5 | 3 | 15 | `S12-S16,S68-S70` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Adult-site blocking and safe-control filtering | 5 | 4 | 20 | `S71,S72` | `S71` pass, `S72` blocked (credential dependency) | QA + Product |
| Command builder (media/preset/auth/output) | 4 | 3 | 12 | `S17-S37,S49,S50,S73-S76` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Runner lifecycle, queue, cancel, persistence | 5 | 3 | 15 | `S38-S40,S77` | Automated pass | QA |
| SwiftUI architecture and accessibility identifiers | 4 | 2 | 8 | `S41-S48` | Mixed (`automated` + `manual`), no failures recorded | QA |
| Real-data extractor/link robustness | 4 | 3 | 12 | `S51-S67,S78` | Manual (hybrid evidence), no failures recorded | QA |
| Release/readiness command-surface validation | 4 | 2 | 8 | `S79,S80` | Automated pass | QA |

## Open Issues

- `S72` remains `blocked` and requires authorized private-video cookies/account access.
- Owner: `QA + Product`
- Remediation target date: `2026-02-18`

## Standards Traceability (critical/high rows)

- Apple HIG + macOS functional expectations
- ISO/IEC/IEEE 29119 (test process discipline)
- ISO/IEC 25010 (functional suitability/reliability)
- WCAG 2.2 / EN 301 549 (functional accessibility expectations)
