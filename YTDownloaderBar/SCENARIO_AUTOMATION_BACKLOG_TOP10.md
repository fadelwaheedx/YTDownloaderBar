# Scenario Automation Backlog (Top 10)

This backlog prioritizes remaining manual scenarios from `SCENARIO_EXECUTION_MATRIX.md` for next automation work.

## Prioritization Method

- `Impact (1-5)`: user-facing risk if this breaks.
- `Effort (1-5)`: engineering complexity to automate.
- `Data readiness (1-3)`: availability of real inputs/fixtures today.
- `Priority score`: `(Impact * 2) + Data readiness - Effort`.

Execution lanes:
- `Local automated`: deterministic tests with stubs/fixtures.
- `Live network`: real-link runtime verification with strict timeout.

## Top 10

| Priority | Scenario | Lane | Impact | Effort | Data readiness | Score | Real data input | Recommended test surface |
|---|---|---|---:|---:|---:|---:|---|---|
| 1 | `S37` Output folder + template artifact naming | Local automated | 5 | 3 | 3 | 10 | `OUTPUT_DIR`, `%(title)s.%(ext)s` | `RunnerIntegrationTests` filesystem assertions |
| 2 | `S74` Output folder with spaces | Local automated | 5 | 3 | 3 | 10 | `/tmp/YT Downloader QA Output` | `RunnerIntegrationTests` path-handling assertions |
| 3 | `S09` Missing `yt-dlp` blocks run + opens onboarding | Local automated | 5 | 3 | 3 | 10 | launch in missing-tools mode | `YTDownloaderBarUITests` blocking-flow assertion |
| 4 | `S10` Missing `ffmpeg` warning (`Continue`/`Cancel`) | Local automated | 4 | 3 | 3 | 8 | video mode with ffmpeg missing | `AppViewModel` integration tests |
| 5 | `S36` Cookies-file auth run path | Local automated | 4 | 3 | 3 | 8 | `COOKIES_FILE` fixture path | `CommandBuilderTests` + integration smoke |
| 6 | `S75` Open-folder toggle OFF runtime behavior | Local automated | 4 | 3 | 3 | 8 | single URL + toggle OFF | `AppViewModel` completion-path test |
| 7 | `S76` Open-folder toggle ON runtime behavior | Local automated | 4 | 3 | 3 | 8 | single URL + toggle ON | `AppViewModel` completion-path test |
| 8 | `S78` Install-log append format | Local automated | 4 | 3 | 3 | 8 | `INSTALL_LOG` with timestamp header | `AppViewModelInstallStateTests` |
| 9 | `S71` Private video without auth error handling | Live network | 4 | 3 | 2 | 7 | `https://www.youtube.com/watch?v=2lAe1cqCOXo` | live runtime smoke + error-contract assertion |
| 10 | `S51` Real link success smoke (`Me at the zoo`) | Live network | 4 | 3 | 2 | 7 | `https://www.youtube.com/watch?v=jNQXAC9IVRw` | live runtime smoke with strict timeout |

## Implementation Best Practices

- Keep local automation deterministic by defaulting to stubs and local fixtures.
- Gate live-network tests behind `YT_LIVE_TESTS=1`.
- Use fixed output roots under `/tmp` and clean up after each run.
- Add strict per-test timeouts for live scenarios.
- Assert behavior contracts first (state transitions, args, errors), then side effects (files/logs).
- Keep SwiftUI-facing tests anchored to existing accessibility identifiers.
- Prefer `waitForExistence` and explicit state predicates for stable UI tests.

## Suggested File Targets

- `YTDownloaderBar/YTDownloaderBarUITests/YTDownloaderBarUITests.swift`
- `YTDownloaderBar/YTDownloaderBarTests/AppViewModelInstallStateTests.swift`
- `YTDownloaderBar/YTDownloaderBarTests/CommandBuilderTests.swift`
- `YTDownloaderBar/YTDownloaderBarTests/RunnerIntegrationTests.swift`

## Next Wave (After Top 10)

- `S64` Real playlist full run (`URL_PLAYLIST_CS50`).
- `S65` Real playlist range run (`URL_PLAYLIST_JS`).
- `S66` RD playlist robustness run (`URL_PLAYLIST_RD`).
- `S69` Mixed invalid+valid continue branch runtime.
- `S70` Mixed invalid+valid re-enter branch runtime.
