# Functional Standards Report

## Scope
This report consumes deterministic artifacts from run `20260228T041851Z` for unit/integration, UI, full-suite, isolated UI reruns, and coverage gates.

## Outcome Summary
- Unit/integration (`unit-v2`) passed: 430/430.
- Coverage gate passed for both unit-v2 and full-v2 (`>=80%` aggregate core; module thresholds satisfied).
- UI/full suite had one failing UI test in each broad run, but each failing test passed in immediate isolated reruns (twice each), indicating host-environment instability rather than deterministic app regression.
- Decision is `ready-with-risk` due open mitigation row `R9` (host AX trust instability) and P2 waivers.

## Failure/Flake Triage
- `testQueueAndPresetControlsExist()`:
  - failed in `ui-v2.xcresult`
  - passed in `ui-v2-isolated-fail.xcresult`
  - passed again in `ui-v2-isolated-fail-rerun2.xcresult`
- `testNewDownloadModalShowsControlsAndCancels()`:
  - failed in `full-v2.xcresult`
  - passed in `ui-v2-isolated-newdownload.xcresult`
  - passed again in `ui-v2-isolated-newdownload-rerun2.xcresult`

## Required Deliverables
- `journey-matrix.md`: present
- `gate-summary.json`: present
- `standards-traceability.md`: present
- `risk-register.csv`: present
- `command-transcript.log`: present

