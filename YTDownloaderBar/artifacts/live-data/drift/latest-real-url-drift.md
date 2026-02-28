# Real-URL Drift Lane (2026-02-28T01:37:47Z)

- yt-dlp binary: `/opt/homebrew/bin/yt-dlp`
- yt-dlp version: `2026.02.21`
- Decision: **PASS**
- Reason: all probes passed with no extractor/domain drift

## Probe Results

| Label | URL (redacted) | Status | Extractor | Domain | Duration (s) | Error |
|---|---|---|---|---|---:|---|
| youtube-watch | `https://www.youtube.com/watch` | PASS | `Youtube` | `youtube.com` | 3.36 | - |
| samplelib-mp4 | `https://download.samplelib.com/mp4/sample-5s.mp4` | PASS | `Generic` | `download.samplelib.com` | 1.75 | - |
| vimeo-watch | `https://vimeo.com/76979871` | PASS | `Vimeo` | `vimeo.com` | 4.00 | - |
| dailymotion-watch | `https://www.dailymotion.com/video/x84sh87` | PASS | `Dailymotion` | `dailymotion.com` | 1.64 | - |

## Drift Delta

- No extractor/domain/status drift compared to previous recorded lane.

## Closure Decision

- PASS/WAIVED decision for release gate: **PASS** (artifact JSON: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/live-data/drift/real-url-drift-20260228T013736Z.json`)
