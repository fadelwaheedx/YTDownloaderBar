# yt-dlp Integration Baseline

This app delegates extraction/downloading to upstream `yt-dlp` and tracks `supportedsites.md` directly from the upstream repository.

## Upstream Dependency Mapping

Source:
- `https://github.com/yt-dlp/yt-dlp?tab=readme-ov-file#dependencies`

App-level mapping:
- Required to run downloads: `yt-dlp`
- Strongly recommended for stable media workflows: `ffmpeg`, `ffprobe`
- Strongly recommended for full YouTube support: `yt-dlp-ejs` + JavaScript runtime (`node` preferred by app defaults; `deno`/`bun`/`quickjs` as alternate upstream runtimes)
- Optional performance downloader: `aria2c`
- Runtime default in this app: `--js-runtimes node` with `--remote-components ejs:github`

The Advanced tab now includes a dependency readiness panel that scans these dependencies and shows direct install hints.

## Configuration Surface

The app exposes yt-dlp configuration through:
- Main settings and presets (media type, quality, playlist mode, subtitles, auth, output template, rate/concurrency)
- Advanced raw-args passthrough (`extraYtDlpArguments`) for any unsupported/new yt-dlp flags

## Supported Sites Sync

Source:
- `https://github.com/yt-dlp/yt-dlp/blob/master/supportedsites.md`

Local inventory:
- `docs/supported-websites.txt`

Refresh command:

```bash
cd "/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar"
./scripts/sync_supported_websites.sh
```

## Next Phase Scope (wiki-aligned)

Reference docs:
- `https://github.com/yt-dlp/yt-dlp/wiki/Extractors`
- `https://github.com/yt-dlp/yt-dlp/wiki/FAQ`
- `https://github.com/yt-dlp/yt-dlp/wiki/Plugins`
- `https://github.com/yt-dlp/yt-dlp/wiki/EJS`

Planned implementation focus:
- Extractor-aware troubleshooting in diagnostics (surface extractor key/domain and actionable FAQ hints)
- Plugin-aware error messaging for missing extractors/postprocessors (Pro mode diagnostics)
- EJS runtime health checks and explicit fail-closed messaging when EJS components/runtimes are unavailable
- Per-site recovery guidance mapping (retry/profile/cookies/runtime suggestions)

## Adult-Site Blocking Policy

Even when upstream `yt-dlp` supports a site, the app blocks URLs classified as adult/sex content before enqueue.

Current blocking is enforced in:
- `YTDownloaderBar/Core/URLParser.swift`

Blocking rules include:
- Explicit adult domain suffix list
- Adult TLD checks (`.adult`, `.porn`, `.sex`, `.xxx`)
- Host/content keyword and heuristic checks (`porn`, `sex`, `hentai`, `xxx`, `nsfw`, etc.)
