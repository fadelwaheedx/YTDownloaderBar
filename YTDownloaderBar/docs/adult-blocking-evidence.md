# Adult-Site Blocking Evidence

Run date: 2026-02-11  
Source code under validation: `YTDownloaderBar/Core/URLParser.swift`

## Scope

Explicit blocked-domain validation set:

- `pornhub.com`
- `xvideos.com`
- `xnxx.com`
- `youporn.com`
- `redtube.com`
- `xhamster.com`
- `spankbang.com`
- `chaturbate.com`
- `stripchat.com`
- `onlyfans.com`

Heuristic/path check:

- `https://example.com/nsfw/trailer`

Control URLs that must remain allowed:

- `https://www.youtube.com/watch?v=0X-b60JjHU8`
- `https://www.youtube.com/watch?v=dQw4w9WgXcQ`

## Execution Methods

1. Targeted parser/view-model tests:

```bash
xcodebuild test -project "YTDownloaderBar.xcodeproj" -scheme YTDownloaderBar -destination 'platform=macOS' \
  -only-testing:YTDownloaderBarTests/URLParserTests/testAnalyzeClassifiesBlockedLinks \
  -only-testing:YTDownloaderBarTests/URLParserTests/testValidateRejectsBlockedAdultURLs \
  -only-testing:YTDownloaderBarTests/AppViewModelInstallStateTests/testURLInputAnalysisMarksAdultURLsAsBlocked
```

2. Static domain/keyword controls check using parser configuration:
   - Confirmed all explicit domains are present in `blockedDomainSuffixes`
   - Confirmed keywords (`nsfw`, `porn`, `sex`, `xxx`, `hentai`) are present
   - Confirmed `youtube.com` is not in blocked suffix list

## Results

| Check | Result | Evidence |
|---|---|---|
| Explicit blocked domains (10/10) | PASS | `artifacts/live-data/adult-blocking-notes.log` |
| Heuristic keyword/path blocking (`nsfw`) | PASS | `artifacts/live-data/adult-blocking-notes.log` |
| Control YouTube URLs remain allowed | PASS | `artifacts/live-data/adult-blocking-notes.log` |
| Parser + VM targeted tests | PASS (3 tests, 0 failures) | `artifacts/test-results/adult-blocking-tests.log` |

## Evidence Artifacts

- `artifacts/test-results/adult-blocking-tests.log`
- `artifacts/live-data/adult-blocking-notes.log`
- `YTDownloaderBar/Core/URLParser.swift`

## Verdict

Adult-site blocking validation passed for the explicit domain set and non-adult controls in this run. No false-negative was observed for configured blocked domain suffixes.
