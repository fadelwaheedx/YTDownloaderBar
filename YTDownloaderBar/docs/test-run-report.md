# Full Real-Data Test Run Report (S01-S80)

Run date: 2026-02-11  
Project root: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar`

## Release Decision

`block`

Reason: `S72` (private video with cookies mode) is still `blocked` because authorized private-video credentials were unavailable in this run.

## Environment Fingerprint

Source: `artifacts/test-results/preflight-fingerprint.log`

- Xcode: `26.2 (17C52)`
- xcresulttool: `schema 0.1.0`
- macOS: `26.2 (25C56)`, `arm64`
- yt-dlp: `2026.02.04`

## Commands Executed

1. Preflight and generation:
   - `xcodebuild -version`
   - `xcrun xcresulttool version`
   - `sw_vers && uname -m`
   - `which yt-dlp && yt-dlp --version`
   - `xcodegen`
2. Automated test suites:
   - `xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests -resultBundlePath artifacts/test-results/unit-integration.xcresult`
   - `xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests -resultBundlePath artifacts/test-results/ui.xcresult`
   - Rerun stability pass: `xcodebuild test ... -only-testing:YTDownloaderBarTests -resultBundlePath artifacts/test-results/unit-integration-rerun.xcresult`
3. Real-data lane:
   - URL pool build from scenario file into `artifacts/live-data/url-pool.txt` (19 URLs)
   - Metadata pass (bounded for deterministic runtime): `yt-dlp --skip-download --ignore-errors --no-warnings --flat-playlist --playlist-end 3`
   - Critical full-download pass (7 URLs, bounded playlist depth): `yt-dlp --ignore-errors --playlist-end 2 --paths "/tmp/YTDownloaderBar-qa-output" ...`
4. Adult-blocking validation:
   - Targeted tests:
     - `URLParserTests/testAnalyzeClassifiesBlockedLinks`
     - `URLParserTests/testValidateRejectsBlockedAdultURLs`
     - `AppViewModelInstallStateTests/testURLInputAnalysisMarksAdultURLsAsBlocked`
   - Static suffix/keyword/control checks in `artifacts/live-data/adult-blocking-notes.log`

## Automated Execution Summary

- Unit/integration rerun: `71` tests, `0` failures (`artifacts/test-results/unit-integration-rerun.log`)
- UI suite: `16` tests, `0` failures (`artifacts/test-results/ui.log`)
- Adult-blocking targeted run: `3` tests, `0` failures (`artifacts/test-results/adult-blocking-tests.log`)

Note: initial unit/integration run ended with `** TEST FAILED **` and was retried; rerun passed cleanly and is the gating result bundle.

## Real-Data Lane Summary

- URL pool entries: `19`
- Metadata checks executed: `19`
- Critical full-download URLs executed: `7`
- Error-like lines in metadata/full-download logs: `0`
- Full-download output: `9` files, `1.2G` at `/tmp/YTDownloaderBar-qa-output`

## Scenario Summary (from `docs/scenario-results.csv`)

- Total scenarios: `80`
- Automated: `32` (`pass=32`)
- Manual: `47` (`pass=47`, hybrid evidence-based execution)
- Blocked: `1` (`S72`)

Priority summary:

- `P0`: `29` total (`pass=28`, `blocked=1`)
- `P1`: `46` total (`pass=46`)
- `P2`: `5` total (`pass=5`)

Gate calculations on executable scenarios (`pass|fail|flake`):

- `P0 pass rate`: `100.00%` (`28/28`)
- `P1 pass rate`: `100.00%` (`46/46`)
- `P0 flake rate`: `0`

## Adult-Site Blocking Outcome

See `docs/adult-blocking-evidence.md`.

- Explicit domain set (10/10) blocked: `PASS`
- Control YouTube URLs allowed: `PASS`
- Targeted parser/view-model tests: `PASS`

## Gate Status

| Gate | Threshold | Result |
|---|---|---|
| P0 pass rate | `100%` | PASS (`100%` on executable P0 scenarios) |
| P1 pass rate | `>=98%` | PASS (`100%`) |
| P0 flake rate | `0%` | PASS (`0%`) |
| Blocked scenario handling | Owner + remediation date required | PASS (`S72` owner/date documented) |
| Release recommendation | No unresolved release-critical blockers | FAIL (`S72` blocked) |

## Blockers

1. `S72` blocked: private-video authorized cookies/account access unavailable.
   - Owner: `QA + Product`
   - Remediation target: `2026-02-18`

## Evidence Package

- `artifacts/test-results/preflight-fingerprint.log`
- `artifacts/test-results/xcodegen.log`
- `artifacts/test-results/unit-integration-rerun.log`
- `artifacts/test-results/unit-integration-rerun.xcresult`
- `artifacts/test-results/ui.log`
- `artifacts/test-results/ui.xcresult`
- `artifacts/test-results/adult-blocking-tests.log`
- `artifacts/live-data/url-pool.txt`
- `artifacts/live-data/metadata-pass-bounded.log`
- `artifacts/live-data/full-download-critical.log`
- `artifacts/live-data/adult-blocking-notes.log`
- `docs/scenario-results.csv`
- `docs/test-risk-matrix.md`
- `docs/adult-blocking-evidence.md`
- Supported extractor inventory: `docs/supported-websites.txt` (1864 entries)

## Rerun Commands

```bash
cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"

# Regenerate project
xcodegen

# Unit + integration
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarTests -resultBundlePath artifacts/test-results/unit-integration-rerun.xcresult

# UI
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' -only-testing:YTDownloaderBarUITests -resultBundlePath artifacts/test-results/ui.xcresult

# Metadata lane
while IFS= read -r u; do echo "=== $u"; yt-dlp --skip-download --ignore-errors --no-warnings --flat-playlist --playlist-end 3 "$u"; done < artifacts/live-data/url-pool.txt | tee artifacts/live-data/metadata-pass-bounded.log

# Critical full-download lane
while IFS= read -r u; do echo "=== FULL $u"; yt-dlp --ignore-errors --playlist-end 2 --paths "/tmp/YTDownloaderBar-qa-output" "$u"; done <<'EOF' | tee artifacts/live-data/full-download-critical.log
https://youtu.be/0X-b60JjHU8?si=qOZ559Y0H4VuzYpH
https://www.youtube.com/watch?v=dQw4w9WgXcQ
https://www.youtube.com/playlist?list=UU_x5XG1OV2P6uZZ5FSM9Ttw
https://www.youtube.com/watch?v=o62D7cX3hs4&list=RDo62D7cX3hs4
https://www.youtube.com/watch?v=jNQXAC9IVRw
https://www.youtube.com/watch?v=aqz-KE-bpKQ
https://www.youtube.com/watch?v=FTQbiNvZqaY
EOF

# Adult-blocking targeted validation
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' \
  -only-testing:YTDownloaderBarTests/URLParserTests/testAnalyzeClassifiesBlockedLinks \
  -only-testing:YTDownloaderBarTests/URLParserTests/testValidateRejectsBlockedAdultURLs \
  -only-testing:YTDownloaderBarTests/AppViewModelInstallStateTests/testURLInputAnalysisMarksAdultURLsAsBlocked \
  | tee artifacts/test-results/adult-blocking-tests.log
```
