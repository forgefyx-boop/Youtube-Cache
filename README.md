# VideoFinder — Codemagic iOS project

This repository is prepared to build **VideoFinder** as an iOS app using Capacitor and Codemagic's cloud macOS runner.

## Included

- `www/` — the VideoFinder web app bundled into the iOS app
- `package.json` — Capacitor dependencies
- `capacitor.config.json` — native app identity and web asset location
- `codemagic.yaml` — Codemagic workflow that generates the native iOS project, builds it on a Mac runner, and packages an **unsigned IPA** for Sideloadly

## Upload to GitHub

Upload the *contents* of this folder to the root of your existing repository:

`forgefyx-boop/YouTube-Cache`

The file `codemagic.yaml` must be in the repository root (not inside a subfolder). Commit and push the files.

Then in Codemagic:
1. Open the `YouTube-Cache` application.
2. Go to the `codemagic.yaml` tab and click **Check for configuration files**.
3. Select the `videofinder-ios` workflow.
4. Start a build.
5. When it succeeds, open the build's **Artifacts** section and download `VideoFinder.ipa`.

## Sideloadly

The workflow intentionally produces an **unsigned** IPA. This is intended to be imported into Sideloadly on Windows, where Sideloadly applies signing using your Apple ID. The IPA is not ready for App Store submission or direct installation without signing.

## YouTube API key

The app uses the YouTube Data API key supplied during this conversation, embedded in `www/app.js`. A key embedded in a client app can be extracted by anyone who gets the app. Since it was shared in chat, the safest practice is to rotate it in Google Cloud before distributing the app, then update the fallback key in `www/app.js`.

For this native app, restrict the key to **YouTube Data API v3** at the API restriction level. An HTTP-referrer restriction intended for a normal website may block API calls from the iOS WebView. For stronger protection, put YouTube API calls behind a server-side proxy rather than embedding the key in the app.

## Notes

- This is a Capacitor WebView wrapper around the VideoFinder interface; it does not turn YouTube into a native video catalog.
- Searching requires internet access, a valid API key, and available YouTube Data API quota.
- Playback uses YouTube's embedded player and remains subject to YouTube's availability, policies, and playback restrictions.
- The app identifier is `com.videofinder.youtube`.
- The Codemagic workflow uses a macOS runner and does not require App Store Connect credentials because it creates an unsigned IPA for Sideloadly.

## If the Codemagic build fails

Check the build log at the first failing step. The workflow creates `ios/App/App.xcodeproj` during the build if it is missing, then runs `npx cap sync ios`, CocoaPods, and Xcode. Do not move `codemagic.yaml` out of the repository root.


## Build configuration update

The revised workflow builds through `ios/App/App.xcworkspace` after CocoaPods installation, rather than invoking the `.xcodeproj` directly. This ensures Xcode builds the CocoaPods-integrated workspace. If the next build still fails, expand **Build unsigned iPhone app**, click **load the full log**, and share the first actual `error:` lines (not only the final exit code).


## Xcode 27 deployment target fix

This workflow passes `IPHONEOS_DEPLOYMENT_TARGET=15.0` to `xcodebuild`. The build log showed that the generated Capacitor app and CocoaPods targets were set to iOS 14.0, while the installed Xcode 27.2 SDK only accepts deployment targets from iOS 15.0 upward. The command-line override applies the iOS 15.0 minimum across the app and pod targets for this build.


## iOS 27 launch-crash compatibility fix

This project uses Capacitor 7.4.3, whose generated iOS app uses the older UIKit app lifecycle. Xcode 27's iOS 27 SDK requires the UIScene lifecycle and can terminate an app built without it immediately at launch. To avoid that incompatible SDK/template combination, this workflow intentionally pins Codemagic to Xcode 26.2. The app can still be installed on an iPhone running iOS 27.2.1; the SDK used to build the app does not need to match the iOS version installed on the phone.

Do not change `xcode: 26.2` back to `latest` unless the project is upgraded to a Capacitor release and native iOS project that adopt UIScene.
