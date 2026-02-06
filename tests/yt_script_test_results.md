# YT Downloader Script Test Results

Date: 2026-02-04
Tester: Codex (assistant-run)
macOS: Darwin 25.2.0 (arm64)
yt-dlp version: 2026.01.31
ffmpeg version: 8.0.1
aria2c version: 1.37.0

## Test Data Set
- Short public video URL: (see tests/yt_urls.txt)
- Public playlist URL (>=5 items): (see tests/yt_urls.txt)
- Manual subtitles video URL: (see tests/yt_urls.txt)
- Auto-generated subtitles video URL: (see tests/yt_urls.txt)
- Non-ASCII title video URL: (see tests/yt_urls.txt)
- Private/unlisted video URL: SKIPPED (per request)
- URL list file path: tests/yt_urls.txt

## Output Locations
- Default Downloads folder used:
- Custom folder with spaces: tests/Output Folder

## Scenario Matrix Results
Use ✅ / ❌ / ⚠️ with notes.

1. Cancel at URL source chooser: ⚠️ BLOCKED (app not launchable)
2. Manual entry empty input: ⚠️ BLOCKED (app not launchable)
3. Clipboard input empty: ⚠️ BLOCKED (app not launchable)
4. File input empty file: ⚠️ BLOCKED (app not launchable)
5. URL validation invalid token mixed in: ⚠️ BLOCKED (app not launchable)
6. Single video, best quality, no subs, anon, default output, Terminal: ⚠️ BLOCKED (app not launchable; DNS blocked)
7. Single video, 720p max, anon: ⚠️ BLOCKED (app not launchable; DNS blocked)
8. Audio-only MP3, anon: ⚠️ BLOCKED (app not launchable; DNS blocked)
9. Audio-only FLAC, anon: ⚠️ BLOCKED (app not launchable; DNS blocked)
10. Full playlist, anon: ⚠️ BLOCKED (app not launchable; DNS blocked)
11. Playlist custom range (2–4): ⚠️ BLOCKED (app not launchable; DNS blocked)
12. Playlist range end < start: ⚠️ BLOCKED (app not launchable)
13. Auto subs (selected language): ⚠️ BLOCKED (app not launchable; DNS blocked)
14. All subs: ⚠️ BLOCKED (app not launchable; DNS blocked)
15. Browser cookies auth (Chrome): SKIPPED (per request)
16. cookies.txt auth: SKIPPED (per request)
17. Output folder choose (spaces): ⚠️ BLOCKED (app not launchable)
18. Output folder last used: ⚠️ BLOCKED (app not launchable)
19. Custom filename template (upload_date + channel): ⚠️ BLOCKED (app not launchable)
20. Rate limit 1 MB/s: ⚠️ BLOCKED (app not launchable; DNS blocked)
21. Rate limit custom 500K: ⚠️ BLOCKED (app not launchable; DNS blocked)
22. Run in background + open folder: ⚠️ BLOCKED (app not launchable)
23. Run in Terminal + no open folder: ⚠️ BLOCKED (app not launchable)
24. aria2c installed vs not: ⚠️ BLOCKED (app not launchable; DNS blocked)

## Negative Environment (Optional)
1. yt-dlp missing from PATH: Not tested
2. ffmpeg missing: Not tested
3. Network offline: ✅ observed (DNS resolve failure)

## Logs and Artifacts
- yt-dlp.log paths: N/A (blocked)
- Terminal output captured (path or paste): N/A (blocked)
- Screenshots taken: N/A (blocked)
- Signing/notarization: BLOCKED (no Developer ID identity found)

## Issues Found
- Issue 1: `open YT.app` fails with kLSNoExecutableErr even after Info.plist/PkgInfo normalization; `open /tmp/TestApp.app` (fresh osacompile) also fails. Likely GUI/LaunchServices unavailable in this environment.
- Issue 2: DNS resolution blocked for youtube.com in shell (curl/yt-dlp cannot resolve host).
- Issue 3: No Developer ID Application identity found (`security find-identity -p codesigning -v` returns 0); signing/notarization blocked.

## Notes
Bundle normalization applied: Info.plist updated with standard keys; PkgInfo set to `APPLaplt`; applet marked executable. Launch still fails in this environment (also fails for a freshly compiled test app).

Network: `curl -I https://www.youtube.com` fails to resolve host; download scenarios are blocked in this environment unless DNS/network is enabled.
