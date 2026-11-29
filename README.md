# Video Finder — Codemagic iOS project

This project packages the Video Finder YouTube search interface as an iOS app using Capacitor.

## What the app does

- Search YouTube with the Data API v3.
- Play online in the embedded privacy-enhanced YouTube player.
- Each result has **Play**, **Cache**, and **Download** buttons.
- **Cache** uses the embedded `yt-dlp` runtime and keeps the file inside the app `Cache` folder for offline playback.
- **Download** uses the same engine and saves into the app `Downloads` folder, then shows **Saved** in the UI. On iOS these files are visible through Files under the app’s On My iPhone storage.
- Default media format is `bestvideo*+bestaudio/best`.
- Progress bars, per-task cancel, library screen, resume positions, and broken-file marking are included.

## Important build note

The iOS target embeds Python and `yt-dlp` in-process. The Codemagic workflow runs:

```bash
npm install
npx cap add ios   # only if ios/ is absent
npx cap sync ios
npm run prepare:ios
cd ios/App && pod install
xcodebuild ... CODE_SIGNING_ALLOWED=NO
```

`npm run prepare:ios` downloads the Python iOS support runtime, installs `yt-dlp` into it, and adds the runtime folder reference to the generated Xcode project. The first build can take longer because of that runtime.

## Build an unsigned IPA with Codemagic

1. Replace the contents of the GitHub repository with this project, including `codemagic.yaml`.
2. Commit and push to the configured branch.
3. Start the `VideoFinder iOS (unsigned IPA for Sideloadly)` workflow in Codemagic.
4. Download `VideoFinder.ipa` from the successful build artifacts.
5. Sign/install the IPA with Sideloadly.

The workflow pins Xcode 26.2 and sets the deployment target to iOS 15.0. This does not prevent installation on a newer iOS release.

## YouTube API

The app uses the configured YouTube Data API v3 key in `www/app.js`. A key embedded in a client app can be extracted; restrict it to YouTube Data API v3 and monitor quota usage. Do not commit a private or unrestricted key to a public repository.

## Offline playback and resume

Cached/downloaded files are stored as normal files with sidecar metadata in `Documents/Library`. Resume points are stored on-device in localStorage. Files that fail to produce usable output are marked **Broken** and are not offered for playback again until deleted.
