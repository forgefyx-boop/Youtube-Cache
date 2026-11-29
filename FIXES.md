# VideoFinder build fixes

This folder preserves the project files from the uploaded archive and adds fixes for the reported CocoaPods failure and the related native setup problems.

## Changes made

- Added `yt-dlp-capacitor/YtDlpCapacitor.podspec`, which matches the pod name Capacitor requested. The original `YtDlpPlugin.podspec` is still present.
- Added the Python runtime as BeeWare's iOS `Python.xcframework`; the old script incorrectly expected a runnable `Python.framework/bin/python3` on iOS.
- Changed the Codemagic order so Python and the plugin framework are prepared before npm packs the local plugin or `cap add` / `cap sync` can invoke CocoaPods.
- Added an Xcode build phase to process Python's standard library and app packages into the app bundle.
- Removed `os._exit()` from the embedded Python code. It would terminate the whole VideoFinder process after a download. Python now returns a result to Swift.
- Added Python GIL handling, certificate bundle setup, real progress-file polling, and fixed the temporary-file URL types.
- Fixed the web page's plugin lookup so it can use Capacitor's injected `window.Capacitor.Plugins.YtDlpPlugin` bridge without needing a JavaScript bundler.
- Kept all original interface files, plugin source files, package files, and the original podspec.

## Media format trade-off

This version asks yt-dlp for a single MP4 stream (`best[ext=mp4]`). The project does not include an iOS-compatible FFmpeg integration, so it cannot safely combine separate video and audio streams yet. A single MP4 avoids that merge step but can have a lower maximum resolution than separate best-video and best-audio streams.

## Build verification

The project files pass local syntax checks for JavaScript, Swift parsing, the embedded Python snippet, Bash, Ruby, JSON, and YAML. This environment does not have macOS, Xcode, or CocoaPods, and it could not download the Python XCFramework, so a full Codemagic build has not been run here. The next real build should be run in Codemagic.
