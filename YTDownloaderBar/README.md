# YT Downloader (Menu Bar)

macOS 14 menu bar agent for yt-dlp with popover status + advanced panel.

## Distribution Strategy
- Target: direct notarized distribution only for this release train.
- Mac App Store sandbox compatibility is explicitly out of scope for this cycle.
- App updates are managed separately from engine updates (Sparkle for app, in-app verifier + atomic install for engine).
- Sparkle app updates require `SUFeedURL` + `SUPublicEDKey` (EdDSA). If either is missing, app updates stay disabled.

## Sparkle EdDSA Setup
Generate or fetch a Sparkle EdDSA key and print release build overrides:
```
REPO_ROOT="/path/to/YTDownloaderBar"
cd "$REPO_ROOT"
./scripts/setup_sparkle_ed25519.sh
```

Use the printed values in release builds:
```
xcodebuild \
  -project "YTDownloaderBar.xcodeproj" \
  -scheme YTDownloaderBar \
  -configuration Release \
  SPARKLE_PUBLIC_ED_KEY='...base64-public-key...' \
  SPARKLE_APPCAST_URL='https://your-domain.example/appcast.xml' \
  build
```

Or create a local release env file (excluded from git):
```
cp .sparkle.env.example .sparkle.env
# fill SPARKLE_APPCAST_URL and SPARKLE_PUBLIC_ED_KEY
```

`scripts/test_release.sh` loads `.sparkle.env` automatically. Release checks run without Sparkle keys by default (app updates disabled in that build), and fail fast only when `REQUIRE_SPARKLE_RELEASE_KEYS=1`.

## Engine Manifest Signing Workflow
Engine updates are verified against a signed manifest bundled at:
`YTDownloaderBar/Resources/engine-manifest.json`

Manifest format is an envelope:
- `payload`: channels + version records (`version`, `url`, `sha256`)
- `signature`: base64 Ed25519 signature over canonical payload JSON

Signature verification is pinned in code at:
`YTDownloaderBar/Core/Update/EngineManifestVerifier.swift`
(`EngineManifestVerifier.bundledPublicKeyBase64`)

At runtime the app also checks for a signed override manifest at:
`~/Library/Application Support/YTDownloaderBar/engine-manifest.json`
and prefers the newest valid `generatedAt` between bundled and cached manifests.

Recommended update flow:
1. Compute the engine binary SHA256 and update manifest `payload`.
2. Re-sign the canonical payload with your Ed25519 private key.
3. Replace `engine-manifest.json` in the app bundle for release builds, or copy it to the runtime override path for hot refresh.
4. Run manifest/update tests before release.

If a channel has no signed manifest versions, engine update checks for that channel are disabled in-app for that build.

Example local signing command (expects `ENGINE_MANIFEST_PRIVATE_KEY` as base64 raw Ed25519 private key):
```
ENGINE_MANIFEST_PRIVATE_KEY="..." swift -e '
import Foundation
import CryptoKit

let repoRoot = ProcessInfo.processInfo.environment["REPO_ROOT"] ?? FileManager.default.currentDirectoryPath
let manifestPath = "\(repoRoot)/YTDownloaderBar/Resources/engine-manifest.json"
let data = try Data(contentsOf: URL(fileURLWithPath: manifestPath))
let json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
let payloadObject = json["payload"] ?? json
let payloadData = try JSONSerialization.data(withJSONObject: payloadObject, options: [.sortedKeys, .prettyPrinted])

let keyData = Data(base64Encoded: ProcessInfo.processInfo.environment["ENGINE_MANIFEST_PRIVATE_KEY"]!)!
let privateKey = try Curve25519.Signing.PrivateKey(rawRepresentation: keyData)
let signature = privateKey.signature(for: payloadData).base64EncodedString()

let payloadJSON = try JSONSerialization.jsonObject(with: payloadData)
let envelope: [String: Any] = ["payload": payloadJSON, "signature": signature]
let signedData = try JSONSerialization.data(withJSONObject: envelope, options: [.sortedKeys, .prettyPrinted])
try signedData.write(to: URL(fileURLWithPath: manifestPath))
'
```

Verification test commands:
```
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests/EngineManifestVerifierTests
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests/EngineUpdateServiceTests
```

## Build (Xcode)
This repo uses XcodeGen to create the project:
```
cd YTDownloaderBar
xcodegen --version || brew install xcodegen
xcodegen
open YTDownloaderBar.xcodeproj
```
Then Build & Run in Xcode 15+.

## Dependencies
`YTDownloaderBar` is built around upstream `yt-dlp` capabilities. Dependency requirements are:

Base requirement:
- `Python` (`CPython 3.10+` or `PyPy 3.11+`) for source/runtime environments that do not use packaged binaries

Strongly recommended (practical core for best results):
- `ffmpeg` + `ffprobe` (stream merge + post-processing)
- `yt-dlp-ejs` (full YouTube support)
- JavaScript runtime for `yt-dlp-ejs`: `node` (required for in-app YouTube defaults), with `deno`/`bun`/`quickjs` as alternate upstream runtimes

Networking:
- `certifi` (CA root bundle)
- `brotli` or `brotlicffi` (Brotli content-encoding support)
- `websockets` (WebSocket downloads)
- `requests` (HTTPS proxy + persistent connections)

Impersonation / anti-fingerprinting:
- `curl_cffi` (recommended; curl-impersonate bindings)

Metadata:
- `mutagen` (`--embed-thumbnail` for supported formats)
- `AtomicParsley` (thumbnail embedding fallback for mp4/m4a)
- `xattr` or `pyxattr` or `setfattr` (`--xattrs` support on macOS/BSD/Linux)

Dependency lifecycle policy:
- Core dependencies (`yt-dlp`, `ffmpeg`, `aria2c`) are managed separately from full app updates.
- yt-dlp runtime dependencies (`yt-dlp-ejs` + JS runtime) are also installable from in-app install actions.
- Dependency maintenance can be run in-app at any time using `Update Dependencies` (or `Open Update Command…`) without updating the app build.
- App binary updates use Sparkle.
- Engine/tool updates are handled from the app tooling/update flows so dependency refreshes do not require shipping a new app build.
- For package-manager installs (Homebrew/npm), most Python-layer dependencies are resolved by upstream packaging and engine updates rather than manual app-bundle updates.

Example (Homebrew):
```
brew install yt-dlp ffmpeg aria2 node
npm install --global yt-dlp-ejs@latest
```

Supported websites are provided by upstream `yt-dlp` extractors and can change or break at any time.

## Tests
From Xcode: Product > Test

From CLI (after Xcode project is set up):
```
xcodebuild test -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64'
```

Run strict full coverage via test plan (unit + UI + performance + coverage):
```
xcodebuild test \
  -project "YTDownloaderBar.xcodeproj" \
  -scheme YTDownloaderBar \
  -testPlan AllTests \
  -destination 'platform=macOS,arch=arm64,name=My Mac'
```

### Focused test runs
Unit + integration only:
```
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests
```

UI tests only:
```
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarUITests
```

Performance tests only:
```
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS,arch=arm64' -only-testing:YTDownloaderBarTests/URLParserPerformanceTests
```

One-command release gate (tests + macOS release checks):
```
make test-release
```
Artifacts are written under:
`./xcresults/`

## Release and Notarization
Export options are checked in at:
`ExportOptions.plist`

Store notarization credentials in Keychain profile (recommended):
```
./scripts/setup_notary_credentials.sh \
  --profile notary-profile \
  --apple-id "your-apple-id@icloud.com" \
  --team-id "YOURTEAMID"
```

CI/non-interactive setup (preferred) via App Store Connect API key:
```
./scripts/setup_notary_credentials.sh \
  --profile notary-profile \
  --key "/secure/path/AuthKey_ABC123XYZ.p8" \
  --key-id "ABC123XYZ" \
  --issuer "11111111-2222-3333-4444-555555555555"
```

Credential hygiene gate (also runs via `make test-release`):
```
./scripts/check_notary_credential_hygiene.sh
```

Downloader risk-contract gate (also runs via `make test-release`):
```
./scripts/check_downloader_risk_contract.sh
```

Risk-contract normalization rules enforced by the gate:
- Edge-case status values must be exactly `PASS`, `FAIL`, or `WAIVED`.
- Owner values must be explicit (`Team` or `Team + Team`), never placeholders.
- `PASS` rows require due `-`; non-`PASS` rows require UTC due format `YYYY-MM-DDTHH:MM:SSZ`.
- Closure rules are mandatory and status-specific:
  - `PASS STAYS CLOSED WHEN: ...`
  - `WAIVER CLOSES WHEN: ...`
  - `FAIL CLOSES WHEN: ...`
- Inventory mitigation `Exit Signal` rows must start with `CLOSE WHEN: ...`.

Run both release-risk gates together:
```
make check-release-risk-gates
```

Then use the profile with the skill release script:
```
$CODEX_HOME/skills/macos-app-testing/scripts/build_sign_notarize.sh \
  --project "$REPO_ROOT/YTDownloaderBar.xcodeproj" \
  --scheme YTDownloaderBar \
  --export-options-plist "$REPO_ROOT/ExportOptions.plist" \
  --keychain-profile "notary-profile"
```

## Best Practices
- Keep signing secrets out of git and use a Keychain profile instead of plaintext password flags.
- Do not pass `--password` or `--password-env`; the setup script rejects those flags.
- Keep `project.yml` as source of truth and regenerate with `xcodegen` after project-level changes.
- Keep `AllTests.xctestplan` in version control so repeated runs execute the same test matrix.
- Run `xcodebuild -showTestPlans -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar` as a local sanity check before release.
- Use explicit destination (`platform=macOS,arch=arm64,name=My Mac`) to avoid ambiguous destination selection.

## Manual QA Regression Matrix
Suggested real YouTube URLs (manual only):
- Single video: https://youtu.be/0X-b60JjHU8?si=qOZ559Y0H4VuzYpH
- Playlist: https://www.youtube.com/watch?v=o62D7cX3hs4&list=RDo62D7cX3hs4
- Stable non-RD playlist (deterministic for range/parallel tests): https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw

Full scenario packs and coverage matrix:
- `REAL_DATA_80_SCENARIOS.md`
- `SCENARIO_EXECUTION_MATRIX.md`
- `SCENARIO_AUTOMATION_BACKLOG_TOP10.md`

1. URL handling
- Empty URL input blocks start.
- Mixed whitespace URL list splits correctly.
- Invalid URL token prompts continue/re-enter.

2. Media and format
- Video path: best, 1080p, 720p.
- Audio path: mp3, m4a, opus, flac.
- Apple-compatible and Android workaround presets apply expected behavior.

3. Playlist
- Single mode downloads one URL.
- Full playlist mode works with parallel > 1.
- Range mode validates start/end and enforces end >= start.

4. Subtitles
- None, auto with language, and all subtitles options.

5. Authentication
- Anonymous mode.
- Cookies from browser mode.
- Cookies file mode with invalid and valid file path.

6. Dependencies and onboarding
- Missing `yt-dlp` shows onboarding/install guidance.
- Missing `ffmpeg` blocks download startup until installed.
- Missing `aria2c` blocks startup for the accelerated profile until installed.
- Install banner appears only when tools are missing.
- Install/update actions are available from the app (`Install Only Missing Tools`, `Update Dependencies`, `Open Command…`, `Open Update Command…`) and are separate from full app updates.
- "View Install Log" opens `~/Library/Application Support/YTDownloaderBar/install.log`.

7. Runtime behavior
- Start/Stop menu state changes with job state.
- Queue execution is deterministic single-active; per-item parallelism is handled by yt-dlp/aria2 settings.
- Stop cancels single-process runs.
- Stop cancels multi-process playlist runs.
- Popover updates state, last line, and progress.
- Run in background suppresses live progress bar updates.

8. Accessibility
- Status item is labeled and discoverable by VoiceOver.
- Popover controls and panel controls are keyboard reachable.
- Onboarding controls expose accessibility identifiers/labels used by UI tests.

## Release Gate Checklist
- [ ] `xcodebuild test` passes for unit, integration, and UI tests.
- [ ] No data races or deadlocks in concurrent playlist runs.
- [ ] Multi-process cancellation terminates all child processes.
- [ ] Install banner hides after tools are detected.
- [ ] `LSUIElement` agent mode verified (no Dock icon on launch).
- [ ] Settings persist across relaunch.
- [ ] Recent jobs store updates and remains bounded.
- [ ] Log files are created and readable from app menu.
- [ ] Smoke test with real `yt-dlp` + `ffmpeg` on macOS 14.

## Notes
- App runs in menu bar only (no Dock icon).
- Offline integration tests use `Fixtures/yt-dlp-stub`.
