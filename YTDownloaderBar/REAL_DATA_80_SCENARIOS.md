# YT Downloader: 80 Real-Data Test Scenarios

This suite targets the real app behavior in `YTDownloaderBar` (menu-bar flow, panel settings, install flow, runner behavior, and persistence).

## Real Data Set

- `URL_SINGLE_A`: `https://youtu.be/0X-b60JjHU8?si=qOZ559Y0H4VuzYpH`
- `URL_SINGLE_B`: `https://www.youtube.com/watch?v=dQw4w9WgXcQ`
- `URL_PLAYLIST_RD`: `https://www.youtube.com/watch?v=o62D7cX3hs4&list=RDo62D7cX3hs4`
- `URL_PLAYLIST_STABLE`: `https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw`
- `URL_INVALID_TOKEN`: `notaurl`
- `COOKIES_FILE`: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/Fixtures/cookies-youtube-sample.txt`
- `OUTPUT_DIR`: `/tmp/YTDownloaderBar-qa-output`
- `INSTALL_LOG`: `~/Library/Application Support/YTDownloaderBar/install.log`
- `RUN_LOG`: `~/Library/Application Support/YTDownloaderBar/yt-dlp.log`

## Expanded Verified Link Pool

All links below were validated with local `yt-dlp --skip-download` in this environment.

- `URL_SINGLE_C`: `https://www.youtube.com/watch?v=jNQXAC9IVRw`
- `URL_SINGLE_D`: `https://www.youtube.com/watch?v=M7lc1UVf-VE`
- `URL_SINGLE_E`: `https://www.youtube.com/watch?v=aqz-KE-bpKQ`
- `URL_SINGLE_F`: `https://www.youtube.com/watch?v=FTQbiNvZqaY`
- `URL_SINGLE_G`: `https://www.youtube.com/watch?v=9bZkp7q19f0`
- `URL_SINGLE_H`: `https://www.youtube.com/watch?v=60ItHLz5WEA`
- `URL_SINGLE_I`: `https://www.youtube.com/watch?v=fRh_vgS2dFE`
- `URL_SINGLE_J`: `https://www.youtube.com/watch?v=RgKAFK5djSk`
- `URL_SINGLE_K`: `https://www.youtube.com/watch?v=L_jWHffIx5E`
- `URL_SINGLE_L`: `https://www.youtube.com/watch?v=3JZ_D3ELwOQ`
- `URL_SINGLE_B_T42`: `https://www.youtube.com/watch?v=dQw4w9WgXcQ&t=42s`
- `URL_SINGLE_B_SI`: `https://youtu.be/dQw4w9WgXcQ?si=abcdef`
- `URL_SINGLE_B_LIST_CONTEXT`: `https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=UU_x5XG1OV2P6uZZ5FSM9Ttw`
- `URL_PLAYLIST_CS50`: `https://www.youtube.com/playlist?list=PLWKjhJtqVAblfum5WiQblKPwIbqYXkDoC`
- `URL_PLAYLIST_JS`: `https://www.youtube.com/playlist?list=PL4cUxeGkcC9i9Ae2D9Ee1RvylH38dKuET`

## SwiftUI Evidence in Project

SwiftUI is actively used in the app architecture and UI surfaces:

- `YTDownloaderBar/YTDownloaderBar/YTDownloaderBarApp.swift`
- `YTDownloaderBar/YTDownloaderBar/UI/StatusBarController.swift`
- `YTDownloaderBar/YTDownloaderBar/UI/PanelView.swift`
- `YTDownloaderBar/YTDownloaderBar/UI/PopoverView.swift`
- `YTDownloaderBar/YTDownloaderBar/UI/OnboardingView.swift`

## Scenarios

## S01 - First Launch Shows Onboarding
Data: Launch with onboarding reset.
Steps: Start app with `--uitest-reset-onboarding`.
Expected: Onboarding window appears with title "Welcome to YT Downloader".

## S02 - Continue Onboarding Persists
Data: Default user settings store.
Steps: Click `Continue` in onboarding, terminate app, relaunch.
Expected: Onboarding does not appear again (`didCompleteOnboarding=true`).

## S03 - Status Item Is Visible
Data: Normal launch.
Steps: Launch app and wait for status item.
Expected: Status item `yt-downloader-status-item` exists in menu bar.

## S04 - Missing Tools Banner Appears
Data: Launch with `--uitest-missing-tools`.
Steps: Open popover.
Expected: Missing-tools banner appears and lists `yt-dlp`, `ffmpeg`, `aria2c`.

## S05 - Missing Tools Banner Hidden When Tools Exist
Data: Normal environment with installed tools.
Steps: Open popover.
Expected: No missing-tools banner is shown.

## S06 - Install Missing Command Uses Real Tool Names
Data: Missing tools set from scan.
Steps: Open onboarding or popover install section.
Expected: Command text is exactly `brew install <missing list>` with real missing names only.

## S07 - Open Command Path for Installation
Data: Missing tools set.
Steps: Click `Open Command…`.
Expected: Terminal opens with prefilled install command (or fallback clipboard alert if AppleScript fails).

## S08 - View Install Log Opens Real File Location
Data: Any app state.
Steps: Trigger `View Install Log` from menu.
Expected: Finder opens `~/Library/Application Support/YTDownloaderBar/install.log`.

## S09 - Missing yt-dlp Blocks Download and Opens Onboarding
Data: Remove `yt-dlp` from PATH or simulate missing.
Steps: Try start download with `URL_SINGLE_A`.
Expected: Missing dependency alert appears and onboarding is requested.

## S10 - Missing ffmpeg Warning Branches
Data: `yt-dlp` present, `ffmpeg` missing, media type video.
Steps: Start download with `URL_SINGLE_A`, test both alert buttons.
Expected: `Continue` runs job; `Cancel` aborts start.

## S11 - Single URL Download from Panel
Data: `URL_SINGLE_A`.
Steps: Paste in panel text editor and click `Start Download`.
Expected: Runner state moves `idle -> running -> success`.

## S12 - Multi-URL Split by Whitespace and Newlines
Data: `URL_SINGLE_A`, `URL_SINGLE_B` in one text block with mixed spaces/newlines.
Steps: Start from panel.
Expected: URLParser splits to 2 URLs and both are scheduled.

## S13 - Invalid Token Re-enter Branch
Data: `URL_SINGLE_A` + `URL_INVALID_TOKEN`.
Steps: Start and choose `Re-enter` at invalid URL prompt.
Expected: Job does not start.

## S14 - Invalid Token Continue Branch
Data: `URL_SINGLE_A` + `URL_INVALID_TOKEN`.
Steps: Start and choose `Continue` at invalid URL prompt.
Expected: Job proceeds and runner starts.

## S15 - Paste From Clipboard Flow
Data: Clipboard contains `URL_SINGLE_B`.
Steps: Click `Paste from Clipboard`, then `Start Download`.
Expected: Input area matches clipboard content and job starts.

## S16 - Empty Input Is No-op
Data: Empty text editor.
Steps: Click `Start Download`.
Expected: No job starts, no crash, state stays idle.

## S17 - Balanced Profile Applies Real Defaults
Data: Performance profile `Balanced`, concurrent downloads set high in UI.
Steps: Start job and inspect built args/effective job.
Expected: Fragments `16`, aria2c connections `8`, concurrent downloads clamped to `<=4`.

## S18 - High Throughput Profile Applies Real Limits
Data: Performance profile `High Throughput`.
Steps: Start job.
Expected: Fragments `24`, aria2c connections `12`, concurrent downloads clamped to `<=8`.

## S19 - Battery Saver Profile on AC/Battery
Data: Performance profile `Battery Saver`.
Steps: Run once on AC and once on battery (`pmset -g batt` indicates battery).
Expected: Effective fragments `4`, concurrent downloads `<=2`, aria2c `<=4`, default rate limit `1M` when unset.

## S20 - Custom Profile Respects Manual Values
Data: Profile `Custom`; set fragments `7`, parallel `3`, aria2c `5`, rate `2M`.
Steps: Start job.
Expected: Command uses those exact user-entered values.

## S21 - Video Best Quality Mode
Data: Media type `Video with Audio`, quality `Best`, URL `URL_SINGLE_A`.
Steps: Start job.
Expected: Video+audio merge arguments are used and no max-height filter is added.

## S22 - Video 1080p Max Mode
Data: Quality `1080p Max`.
Steps: Start with `URL_SINGLE_A`.
Expected: Format contains `height<=1080` constraint.

## S23 - 720p + Apple Compatible Preset
Data: Quality `720p Max`, compatibility `Apple compatible (H.264)`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes iOS extractor args and mp4-friendly selection.

## S24 - Android Workaround Preset
Data: Compatibility `Android workaround`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes android extractor args.

## S25 - Force H.264 Recode Preset
Data: Compatibility `Force H.264 recode`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--recode-video mp4`.

## S26 - Audio MP3 Path
Data: Media type `Audio Only`, format `MP3`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `-x --audio-format mp3 --embed-thumbnail`.

## S27 - Audio M4A Path
Data: Media type `Audio Only`, format `M4A`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--audio-format m4a`.

## S28 - Audio Opus and FLAC Paths
Data: Media type `Audio Only`, formats `Opus` then `FLAC`.
Steps: Run two starts with `URL_SINGLE_A`.
Expected: One run uses `--audio-format opus`, second uses `--audio-format flac`.

## S29 - Playlist Single Mode
Data: Playlist mode `Single`, URL `URL_PLAYLIST_RD`.
Steps: Start job.
Expected: Command includes `--no-playlist` and downloads only one item.

## S30 - Playlist Full Mode With Parallelism
Data: Playlist mode `Full Playlist`, concurrent downloads `4`, URL `URL_PLAYLIST_STABLE`.
Steps: Start job.
Expected: Full playlist mode is used; with supported yt-dlp, `--concurrent-downloads 4` is applied.

## S31 - Playlist Range Valid Window
Data: Playlist mode `Range`, start `1`, end `3`, URL `URL_PLAYLIST_STABLE`.
Steps: Start job.
Expected: Command includes `--playlist-start 1 --playlist-end 3`.

## S32 - Playlist Range Invalid Window
Data: Playlist mode `Range`, start `10`, end `3`, URL `URL_PLAYLIST_STABLE`.
Steps: Start job.
Expected: Runner surfaces yt-dlp failure to user (`lastErrorMessage` non-empty).

## S33 - Subtitles Auto with Language
Data: Subtitle mode `Auto`, language `en`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--write-auto-sub --sub-lang en`.

## S34 - Subtitles All
Data: Subtitle mode `All`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--write-subs --all-subs`.

## S35 - Auth Cookies From Browser
Data: Auth mode `Cookies from Browser`, browser `chrome`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--cookies-from-browser chrome`.

## S36 - Auth Cookies File
Data: Auth mode `Cookies File`, path `COOKIES_FILE`.
Steps: Start with `URL_SINGLE_A`.
Expected: Command includes `--cookies <COOKIES_FILE>` and run starts.

## S37 - Output Folder and Template
Data: Output folder `OUTPUT_DIR`, template `%(title)s.%(ext)s`.
Steps: Start with `URL_SINGLE_A`.
Expected: Output file is written under `/tmp/YTDownloaderBar-qa-output` using template naming.

## S38 - Run in Background Behavior
Data: Toggle `Run in background` ON.
Steps: Start with `URL_SINGLE_A`; open popover while running.
Expected: Live progress bar is suppressed and status line says background/log message.

## S39 - Cancel Behavior (Single + Multi)
Data: Case A single URL `URL_SINGLE_A`; Case B playlist `URL_PLAYLIST_STABLE` with parallel >1.
Steps: Start each case, then press cancel/stop while running.
Expected: State transitions to `canceled`; active process(es) terminate.

## S40 - Persistence: Settings + Recent Jobs Cap
Data: Run 22 jobs with mixed URLs/settings.
Steps: Relaunch app and inspect persistence files.
Expected: `SettingsModel` persists, onboarding flag persists, and `recent_jobs.json` keeps max 20 newest-first entries.

## S41 - SwiftUI Import Coverage Check
Data: Source tree under `YTDownloaderBar/YTDownloaderBar`.
Steps: Run `rg "^import SwiftUI$"`.
Expected: SwiftUI imports exist in app entry, status bar controller, and all major views.

## S42 - SwiftUI App Lifecycle Entry
Data: `YTDownloaderBarApp.swift`.
Steps: Inspect app entrypoint.
Expected: `@main` SwiftUI `App` exists and app scene compiles.

## S43 - Popover Is Hosted via SwiftUI
Data: Runtime popover.
Steps: Open popover from status item.
Expected: Popover content is backed by `NSHostingController(rootView: PopoverView(...))`.

## S44 - Panel Is Hosted via SwiftUI
Data: Runtime panel.
Steps: Open `Open Panel…` from menu.
Expected: Panel renders SwiftUI `PanelView` and responds to state changes.

## S45 - Onboarding Is Hosted via SwiftUI
Data: First launch or reset onboarding.
Steps: Open onboarding window.
Expected: Onboarding renders SwiftUI `OnboardingView` with working action buttons.

## S46 - SwiftUI Accessibility Identifiers: Panel
Data: Panel controls.
Steps: Open panel and inspect identifiers.
Expected: `input-urls`, `start-download`, and `output-folder` are discoverable.

## S47 - SwiftUI Accessibility Identifiers: Popover
Data: Popover controls.
Steps: Open popover during idle and run states.
Expected: `status-text`, `download-progress`, `last-log-line`, `cancel-download` appear per state.

## S48 - SwiftUI Conditional View: Missing Tools Banner
Data: With and without `--uitest-missing-tools`.
Steps: Open popover in both modes.
Expected: Banner appears only when tool scan reports missing binaries.

## S49 - SwiftUI Binding: Run Options Toggles
Data: `Run in background`, `Open folder when done`.
Steps: Toggle each value in panel and relaunch app.
Expected: Values persist through `SettingsStore` and are applied to new jobs.

## S50 - SwiftUI Binding: Playlist Range Controls
Data: Playlist mode `Range`.
Steps: Set start/end in Stepper/TextField, start job.
Expected: Command receives selected `--playlist-start` and optional `--playlist-end`.

## S51 - Real Link C (Me at the zoo)
Data: `URL_SINGLE_C`.
Steps: Start download in video mode.
Expected: Run succeeds and writes output/log lines for video id `jNQXAC9IVRw`.

## S52 - Real Link D (YouTube API Demo)
Data: `URL_SINGLE_D`.
Steps: Start download in video mode.
Expected: Download flow runs successfully with no parser errors.

## S53 - Real Link E (Big Buck Bunny 4K)
Data: `URL_SINGLE_E`.
Steps: Start in video mode with quality caps (1080/720).
Expected: Format selection respects max-height constraints.

## S54 - Real Link F (Toto - Africa)
Data: `URL_SINGLE_F`.
Steps: Run audio-only MP3 mode.
Expected: Extract-audio path executes and log includes audio conversion args.

## S55 - Real Link G (Gangnam Style)
Data: `URL_SINGLE_G`.
Steps: Run Apple-compatible preset.
Expected: iOS extractor args are applied unless auth mode disables them.

## S56 - Real Link H (Alan Walker - Faded)
Data: `URL_SINGLE_H`.
Steps: Run subtitles `Auto` with `en`.
Expected: Subtitle flags appear and no configuration crash occurs.

## S57 - Real Link I (Justin Bieber - Sorry)
Data: `URL_SINGLE_I`.
Steps: Run subtitles `All`.
Expected: Command includes `--write-subs --all-subs`.

## S58 - Real Link J (See You Again)
Data: `URL_SINGLE_J`.
Steps: Run with custom rate limit `1M`.
Expected: Command includes `--limit-rate 1M`.

## S59 - Real Link K (All Star)
Data: `URL_SINGLE_K`.
Steps: Run with custom template `%(title)s [%(id)s].%(ext)s`.
Expected: Output filename uses title + id format.

## S60 - Real Link L (Flexin' On Ya)
Data: `URL_SINGLE_L`.
Steps: Run with `Run in background` ON.
Expected: Progress UI is suppressed while job still executes.

## S61 - Timestamped Link Resolution
Data: `URL_SINGLE_B_T42`.
Steps: Start video job.
Expected: URL with `t=` parameter is accepted and normalized by yt-dlp.

## S62 - Share Link With `si` Parameter
Data: `URL_SINGLE_B_SI`.
Steps: Start video job.
Expected: Share query parameter does not break parsing or download.

## S63 - Watch URL In Playlist Context
Data: `URL_SINGLE_B_LIST_CONTEXT`.
Steps: Run once in playlist single mode and once full playlist mode.
Expected: Single mode downloads one item; full mode can traverse playlist context.

## S64 - CS50 Playlist Full Download Path
Data: `URL_PLAYLIST_CS50`.
Steps: Playlist mode `Full`, concurrent downloads >1.
Expected: Multi-item playlist processing works with stable queue behavior.

## S65 - JS Playlist Range Path
Data: `URL_PLAYLIST_JS`.
Steps: Playlist mode `Range`, start `1`, end `5`.
Expected: Exactly selected range is targeted by generated args.

## S66 - RD Playlist Robustness
Data: `URL_PLAYLIST_RD`.
Steps: Run full playlist with parallelism.
Expected: Job handles dynamic/algorithmic list context without app crash.

## S67 - Mixed Batch: 2 Singles + 1 Playlist
Data: `URL_SINGLE_A`, `URL_SINGLE_C`, `URL_PLAYLIST_STABLE`.
Steps: Paste all in one input block and start.
Expected: Parser splits all tokens and runner attempts each entry according to playlist mode.

## S68 - Duplicate URL Behavior
Data: Same URL repeated 3 times (`URL_SINGLE_B`).
Steps: Start with all duplicates in input.
Expected: App does not crash; duplicate entries are processed as provided.

## S69 - Mixed Invalid + Valid, Continue
Data: `URL_INVALID_TOKEN`, `URL_SINGLE_D`, `URL_SINGLE_E`.
Steps: Start and choose `Continue`.
Expected: Job starts and valid URLs proceed despite invalid token warning.

## S70 - Mixed Invalid + Valid, Re-enter
Data: `URL_INVALID_TOKEN`, `URL_SINGLE_D`, `URL_SINGLE_E`.
Steps: Start and choose `Re-enter`.
Expected: Job is canceled before process launch.

## S71 - Private Video Without Auth
Data: `https://www.youtube.com/watch?v=2lAe1cqCOXo`.
Steps: Auth mode `None`, start job.
Expected: Runner returns a readable auth/private-video error without crashing.

## S72 - Cookies File Auth Failure Remediation
Data: `URL_SINGLE_A` + missing/expired `COOKIES_FILE`.
Steps: Auth mode `Cookies File`, select invalid cookies path, start job.
Expected: Command includes cookie argument and app returns a readable cookies-file remediation error without crashing.

## S73 - Browser Cookies Mode Input
Data: `URL_SINGLE_A`, browser `chrome`.
Steps: Auth mode `Cookies from Browser`, start job.
Expected: Command contains `--cookies-from-browser chrome`.

## S74 - Output Folder With Spaces
Data: Output folder `/tmp/YT Downloader QA Output`.
Steps: Start job with `URL_SINGLE_B`.
Expected: Path is handled correctly and directory is created automatically.

## S75 - Open Folder Toggle OFF
Data: `Open folder when done` OFF.
Steps: Complete successful single download.
Expected: Finder is not auto-opened after completion.

## S76 - Open Folder Toggle ON
Data: `Open folder when done` ON.
Steps: Complete successful single download.
Expected: Finder opens configured output folder on success.

## S77 - Cancel During Multi-Process Playlist
Data: `URL_PLAYLIST_STABLE`, playlist full, concurrent downloads `8`.
Steps: Start job and cancel during active workers.
Expected: All worker processes terminate and state becomes `canceled`.

## S78 - Install Log Append Format
Data: Missing tools install attempt.
Steps: Trigger `Install Missing`, then inspect `INSTALL_LOG`.
Expected: New run appends with ISO timestamp header and streamed install output.

## S79 - SwiftUI UI Test Plan Coverage
Data: Scheme `YTDownloaderBar`, plan `AllTests`.
Steps: Run UI smoke `YTDownloaderBarUITests/YTDownloaderBarUITests/testLaunchesAndShowsStatusItem`.
Expected: SwiftUI-hosted status item and popover routes remain testable and pass.

## S80 - End-to-End Command Surface Readiness
Data: Project path + scripts + export options.
Steps: Validate `run_xcode_tests.sh --help`, `build_sign_notarize.sh --help`, and `ExportOptions.plist`.
Expected: Full test + release command surfaces are ready; notarization waits only for credentials.
