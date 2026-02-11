# Ownership Coverage Checklist (Production App)

Use this checklist to convert current single-owner risk into durable coverage for production code.

Current status:
- All checklist items are intentionally unchecked until human ownership and review policy changes are implemented and verified.

## Owner coverage

- [ ] Assign two human maintainers for `YTDownloaderBar/YTDownloaderBar/Core/`.
- [ ] Assign two human maintainers for `YTDownloaderBar/YTDownloaderBar/UI/`.
- [ ] Assign two human maintainers for `YTDownloaderBar/YTDownloaderBar/ViewModels/`.
- [ ] Replace `codex@local` in `CODEOWNERS` with a second human maintainer identity.
- [ ] Confirm app entrypoint ownership for `YTDownloaderBar/YTDownloaderBar/YTDownloaderBarApp.swift`.
- [ ] Confirm security-relevant config ownership for `YTDownloaderBar/YTDownloaderBar/Info.plist` and `entitlements.plist`.

## Review rules

- [ ] Require at least 2 reviewers for production path changes.
- [ ] Require one reviewer from outside the change author's primary area.
- [ ] Reject change integration when required owners are missing from review.

## Operational resilience

- [ ] Document a backup maintainer for each production area (`Core`, `UI`, `ViewModels`).
- [ ] Run monthly ownership audit using `ownership-map-out-production-app`.
- [ ] Re-run risk report after each release candidate and review bus factor trend.

## Security ownership coverage

- [ ] Assign primary + backup human owners for `YTDownloaderBar/YTDownloaderBar/Core/URLParser.swift` and `YTDownloaderBar/YTDownloaderBar/ViewModels/AppViewModel.swift` (input validation boundary).
- [ ] Assign primary + backup human owners for `YTDownloaderBar/YTDownloaderBar/Core/Runner.swift` (command execution and logging boundary).
- [ ] Assign primary + backup human owners for `YTDownloaderBar/YTDownloaderBar/Core/SettingsStore.swift` and `YTDownloaderBar/YTDownloaderBar/Core/RecentJobsStore.swift` (local sensitive-data persistence boundary).
- [ ] Assign primary + backup human owners for `YTDownloaderBar/YTDownloaderBar/Core/ToolLocator.swift` (trusted executable resolution boundary).
- [ ] Require one security-aware reviewer for changes touching any `SBP-001..SBP-006` path.
- [ ] Record ownership handoff for these files in `CODEOWNERS` and confirm enforcement on pull requests.

## Exit criteria

- [ ] No production directory has effective single-owner coverage.
- [ ] Ownership report shows improved concentration (hidden-owner share below 60%).
- [ ] Team can patch and ship production code when any one maintainer is unavailable.
