# Scenario Execution Matrix

Scope: maps `S01-S80` from `REAL_DATA_80_SCENARIOS.md` to current execution state.

Status legend:
- `Automated`: covered by existing unit/integration/UI/readiness execution.
- `Manual`: requires human execution/verification.
- `Blocked`: cannot be completed without missing external credentials/data.

| Scenario | Status | Current Coverage Evidence |
|---|---|---|
| S01 | Automated | `YTDownloaderBarUITests.testOnboardingDisplay` |
| S02 | Automated | `SettingsStoreTests.testOnboardingPersistence` |
| S03 | Automated | `YTDownloaderBarUITests.testLaunchesAndShowsStatusItem` |
| S04 | Automated | `YTDownloaderBarUITests.testInstallBannerBehavior` |
| S05 | Automated | `YTDownloaderBarUITests.testInstallBannerHiddenWhenToolsPresent` |
| S06 | Manual | Install command content not asserted by tests |
| S07 | Manual | Terminal-prefill path not asserted by tests |
| S08 | Manual | `View Install Log` visibility tested; open action not asserted |
| S09 | Manual | Missing-yt-dlp branch needs end-to-end manual check |
| S10 | Manual | ffmpeg warning branch needs manual alert-path verification |
| S11 | Automated | `YTDownloaderBarUITests.testFullMultipleScenariosWorkflow` |
| S12 | Automated | `URLParserTests.testSplit` + `testSplitEmptyInput` |
| S13 | Automated | `YTDownloaderBarUITests.testInvalidURLReenterKeepsAppIdle` |
| S14 | Automated | `YTDownloaderBarUITests.testInvalidURLContinueStartsRun` |
| S15 | Automated | `YTDownloaderBarUITests.testPasteFromClipboardStartsRun` |
| S16 | Automated | `YTDownloaderBarUITests.testEmptyInputStartKeepsIdle` |
| S17 | Manual | Balanced profile transformations not unit-tested |
| S18 | Manual | High Throughput profile transformations not unit-tested |
| S19 | Manual | Battery mode branch depends on live battery state |
| S20 | Manual | Custom profile pass-through not explicitly asserted |
| S21 | Automated | `CommandBuilderTests.testVideoArgs` (video path coverage) |
| S22 | Automated | `CommandBuilderTests.testVideo1080QualityAddsHeightConstraint` |
| S23 | Automated | `CommandBuilderTests.testVideoArgs` (720 + Apple-compatible) |
| S24 | Manual | Android preset path not explicitly asserted |
| S25 | Automated | `CommandBuilderTests.testForceH264AddsRecodeVideo` |
| S26 | Automated | `CommandBuilderTests.testAudioArgs` |
| S27 | Manual | M4A audio path not explicitly asserted |
| S28 | Manual | Opus/FLAC paths not explicitly asserted |
| S29 | Manual | Single-mode playlist with real playlist URL not asserted |
| S30 | Automated | `CommandBuilderTests.testMultiProcessFallbackWithoutConcurrentDownloads` + `RunnerIntegrationTests` multi-process paths |
| S31 | Automated | `CommandBuilderTests.testPlaylistRangeArgs` |
| S32 | Manual | Invalid range error path with live yt-dlp not explicitly asserted |
| S33 | Automated | `CommandBuilderTests.testSubtitleAndRateAndAria2Args` |
| S34 | Manual | "All subtitles" path not explicitly asserted |
| S35 | Automated | `CommandBuilderTests.testCookiesDisableYoutubeClientOverride` (browser cookies arg path) |
| S36 | Manual | Cookies-file auth run path not explicitly asserted |
| S37 | Manual | Output folder/template final artifact naming not asserted |
| S38 | Automated | `RunnerIntegrationTests.testRunnerBackgroundModeSuppressesLiveProgress` |
| S39 | Automated | `RunnerIntegrationTests.testRunnerCancelSingleProcess` + `testRunnerMultiProcessCancel` + `YTDownloaderBarUITests.testRunCancelWorkflow` |
| S40 | Automated | `SettingsStoreTests` + `RecentJobsStoreTests` |
| S41 | Automated | SwiftUI import check via `rg '^import SwiftUI$'` |
| S42 | Manual | SwiftUI lifecycle entry reviewed, not asserted by test |
| S43 | Manual | Popover hosting via SwiftUI is code-reviewed only |
| S44 | Manual | Panel hosting via SwiftUI is code-reviewed only |
| S45 | Manual | Onboarding hosting via SwiftUI is code-reviewed only |
| S46 | Automated | UI tests interact with `input-urls` and `start-download` identifiers |
| S47 | Automated | UI tests assert `status-text` and `cancel-download` availability |
| S48 | Automated | Missing-tools banner conditional path covered by UI tests |
| S49 | Automated | `SettingsStoreTests.testRunOptionTogglesPersist` |
| S50 | Automated | `CommandBuilderTests.testPlaylistRangeWithoutEndOmitsPlaylistEndArg` |
| S51 | Manual | Real-link live download scenario |
| S52 | Manual | Real-link live download scenario |
| S53 | Manual | Real-link + quality cap scenario |
| S54 | Manual | Real-link audio extraction scenario |
| S55 | Manual | Real-link compatibility preset scenario |
| S56 | Manual | Real-link subtitles-auto scenario |
| S57 | Manual | Real-link subtitles-all scenario |
| S58 | Manual | Real-link rate-limit scenario |
| S59 | Manual | Real-link template naming scenario |
| S60 | Manual | Real-link background-run scenario |
| S61 | Manual | Timestamp-parameter URL runtime scenario |
| S62 | Manual | `si`-parameter share URL runtime scenario |
| S63 | Manual | Watch+playlist-context runtime scenario |
| S64 | Manual | CS50 playlist full run scenario |
| S65 | Manual | JS playlist range run scenario |
| S66 | Manual | RD playlist robustness live-run scenario |
| S67 | Manual | Mixed singles+playlist batch runtime scenario |
| S68 | Manual | Duplicate URL runtime behavior scenario |
| S69 | Manual | Mixed invalid+valid continue branch runtime scenario |
| S70 | Manual | Mixed invalid+valid re-enter branch runtime scenario |
| S71 | Manual | Private-video auth error runtime scenario |
| S72 | Blocked | Requires valid authorized cookies/account access for target private video |
| S73 | Manual | Browser-cookie runtime path (arg-level unit coverage exists) |
| S74 | Manual | Output path with spaces runtime scenario |
| S75 | Manual | "Open folder when done" OFF runtime scenario |
| S76 | Manual | "Open folder when done" ON runtime scenario |
| S77 | Automated | `RunnerIntegrationTests.testRunnerMultiProcessCancel` |
| S78 | Manual | Install-log append format runtime scenario |
| S79 | Automated | Readiness execute run executed `testFullMultipleScenariosWorkflow` |
| S80 | Automated | Scripts and command surfaces validated in readiness execution |

## Snapshot

- Automated: `32`
- Manual: `47`
- Blocked: `1`
