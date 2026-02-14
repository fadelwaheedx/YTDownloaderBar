# macOS Best Practices Audit

Date: 2026-02-06
Project: /Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar

## Context

- App type: menu bar utility (`LSUIElement=true`)
- UI stack: SwiftUI app lifecycle with AppKit interop (`AppDelegate`, `NSStatusItem`, `NSPopover`)
- Distribution focus: direct distribution readiness (archive/sign/notarize path exists)
- Distribution stance: direct-notarized release path is explicit; Mac App Store compatibility is out of scope for this cycle.

## Checks Run

1. Release build + release checks
- Build command:
  - `xcodebuild -project "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -configuration Release -destination "platform=macOS,arch=arm64,name=My Mac" -derivedDataPath /tmp/ytddb-release-check build`
- Release check command:
  - `/Users/fadelwaheed/.codex/skills/macos-best-practices/scripts/macos_release_check.sh "/tmp/ytddb-release-check/Build/Products/Release/YT Downloader.app"`
- Result after fixes:
  - PASS: code signature, team identifier, hardened runtime, universal slices, LSUIElement
  - WARN: app sandbox entitlement not enabled, stapled notarization ticket missing

2. Full test plan
- `xcodebuild test -project "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -testPlan AllTests -destination "platform=macOS,arch=arm64,name=My Mac" -derivedDataPath /tmp/ytddb-tests`
- Result: `** TEST SUCCEEDED **`
- Unit/integration/performance: 39 passed, 0 failed
- UI: 14 passed, 0 failed

3. Command capability-timeout regression tests
- New targeted test:
  - `xcodebuild test -project "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination "platform=macOS,arch=arm64,name=My Mac" -only-testing:YTDownloaderBarTests/CommandBuilderTests/testSupportsConcurrentDownloadsTimesOutForHungHelpProbe -derivedDataPath /tmp/ytddb-targeted`
- Full CommandBuilderTests:
  - `xcodebuild test -project "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination "platform=macOS,arch=arm64,name=My Mac" -only-testing:YTDownloaderBarTests/CommandBuilderTests -derivedDataPath /tmp/ytddb-cb`
- Result: 10 passed, 0 failed

## Fixes Applied

1. Enabled hardened runtime for release builds.
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/project.yml`
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar.xcodeproj/project.pbxproj`

2. Added robust timeout and hard-kill fallback for `yt-dlp --help` capability probing.
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBar/Core/CommandBuilder.swift`

3. Added regression test for hung help probe and a hanging stub fixture.
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/CommandBuilderTests.swift`
- `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/YTDownloaderBarTests/Resources/yt-dlp-stub-hang-help`

## Remaining Gaps

1. App sandbox entitlement is not enabled.
- Current status is acceptable for direct-distribution workflows that rely on external CLI tools.
- If App Store distribution is required, this must be revisited with a sandbox-compatible execution model.

2. Sparkle update feed infrastructure is still environment-driven.
- App now requires both `SUFeedURL` and `SUPublicEDKey` to enable Sparkle update checks.
- Provide these via `SPARKLE_APPCAST_URL` and `SPARKLE_PUBLIC_ED_KEY` build settings for release builds.
- Key setup helper: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/scripts/setup_sparkle_ed25519.sh`
- Release gate (`scripts/test_release.sh`) now enforces these values for `Release` configuration and validates URL/key format before building.

3. Notarization stapling is not completed in local checks.
- Expected until a real notarization submission is run with valid credentials and artifact export.

4. `CommandBuilderTests/testAudioArgs` is extremely slow in this environment.
- Latest run observed: ~503.8s for that single test while other CommandBuilder tests are sub-5s.
- This appears to be host-app test harness overhead rather than command construction logic.
- Recommended: move `CommandBuilderTests` to a logic test target (no app host) to keep unit tests fast and deterministic.

## Suggested Next Actions

1. Decide distribution mode explicitly (`Direct` vs `App Store`) and keep entitlement policy aligned.
2. If `Direct`, run archive/export/notarize/staple using release artifacts and verify stapling in CI/release checklist.
3. If `App Store`, run a sandbox feasibility spike for tool invocation and external file workflows.
4. Split pure unit tests into a hostless test target to remove >500s startup overhead from command-builder tests.
