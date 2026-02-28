# UI Stability Lane (20260228T012151Z)

- Destination: `platform=macOS,arch=arm64`
- Runs: 3 consecutive non-parallel targeted UI runs
- Target tests: `YTDownloaderBarUITests/YTDownloaderBarUITests/testDuplicateQuickRunShowsBlockMessageAndDoesNotEnqueueSecondJob,YTDownloaderBarUITests/YTDownloaderBarUITests/testRemoveCompletedQueueItemDoesNotSurfaceDiskIssue,YTDownloaderBarUITests/YTDownloaderBarUITests/testPasteFromClipboardStartsRun,YTDownloaderBarUITests/YTDownloaderBarUITests/testPopoverOpenClose`
- Result: PASS (no interruption-caused failure observed)
- Run logs:
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/ui-nonparallel-run1-20260228T012151Z.log`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/ui-nonparallel-run2-20260228T012151Z.log`
  - `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/ui-nonparallel-run3-20260228T012151Z.log`
- Popover step probe:
  - log: `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/popover-step-targeted-20260228T012151Z.log`
  - probe JSON (artifact): `/Users/fadelwaheed/Desktop/untitled folder/YTDownloaderBar/artifacts/test-results/ui-stability/popover-step-probe-20260228T012151Z.json`
  - probe JSON (tmp runner path): `/tmp/YTDownloaderBar-popover-step-probe-20260228T012151Z.json`
- Probe payload missing (test may have passed without emitting host probe file).
