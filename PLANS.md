# PLANS.md

## Current Plan: YTDownloaderBar Stability and Regression

### Goal
Keep the menu bar downloader production-ready by prioritizing deterministic cancel behavior, install/onboarding correctness, logging integrity, and repeatable test coverage.

### Work Streams
1. Install/onboarding correctness
- Ensure install status cannot report success while required tools are still missing.
- Keep install banner visible when dependencies are incomplete.

2. Runner safety
- Keep multi-process cancellation deterministic.
- Keep logging serialized and readable under parallel workloads.

3. Test coverage
- Maintain unit tests for command building, settings persistence, parser behavior, and install-state logic.
- Maintain UI tests for onboarding display, popover behavior, run/cancel flow, and banner visibility.

4. Release gate
- Run full `xcodebuild test` before shipping.
- Validate at least one real-link manual workflow (single + playlist smoke).

### Execution Order
1. Implement code changes.
2. Run targeted tests.
3. Run full suite.
4. Run manual smoke validation.
5. Ship only on clean pass.
