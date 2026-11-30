# YTKACE Codemagic upload bundle

This bundle prepares the modified YTKACE source for a cloud build. Codemagic compiles the Theos tweak, injects it into a compatible YouTube IPA, and publishes the resulting `.ipa` as a build artifact.

## What is included

- `codemagic.yaml` — the Codemagic workflow definition (must be at the GitHub repository root).
- `codemagic-build.sh` — the build script used by that workflow.
- `YTKACE-source.zip` — the modified YTKACE source tree, including the channel-download button and Start Video At setting.

## 1. Upload to GitHub

1. Extract `YTKACE-Codemagic-Upload.zip` on your iPhone or computer.
2. Create a **private** repository on GitHub.
3. Open the repository in Safari or a desktop browser and choose **Add file → Upload files**.
4. Upload these three files to the repository's top level: `codemagic.yaml`, `codemagic-build.sh`, and `YTKACE-source.zip`.
5. Commit the upload. Do not put them inside another folder; Codemagic must see `codemagic.yaml` at the repository root.

## 2. Connect Codemagic

1. Open https://codemagic.io/ and sign in with GitHub.
2. Add the private GitHub repository as an app.
3. Let Codemagic detect `codemagic.yaml` and select the workflow named `ytkace-ipa`.
4. In the app's **Environment variables**, create a variable group named `ytkace_build`.
5. Inside that group, add `YOUTUBE_IPA_URL`.
6. Set the value to a **direct download URL** for a compatible, decrypted YouTube IPA that you are allowed to use. Mark this variable as Secret.
7. Save the settings and start the `ytkace-ipa` build.

### Which YouTube IPA should I use?

The modified source's README documents YouTube **21.47.6** as its iOS 17+ base. Your iPhone 13 is on an iOS version newer than iOS 17, so use an iOS 17+-compatible YouTube base that matches the source's supported runtime. A newer base may build but its private YouTube interfaces may not match this source. The workflow checks that the download is a valid YouTube IPA; it does not decrypt App Store files for you.

The base IPA must be decrypted before injection. Codemagic cannot supply or decrypt the YouTube app. Use only a copy you are legally allowed to use.

## 3. Download the build result

When the Codemagic build finishes, open its **Artifacts** section and download the file ending in `.ipa`. The `.deb` artifact is the tweak package, not the installable YouTube app.

The workflow ad-hoc signs the repackaged bundle so it can be packaged. This is not an Apple Developer distribution signature. Sideloadly must sign the IPA for your iPhone when you install it.

## 4. Install with Sideloadly

Sideloadly is a Windows/macOS desktop app, not an iPhone app. When you have access to a Windows PC or Mac:

1. Download Sideloadly from https://sideloadly.io/.
2. Connect your iPhone to the computer and trust it if prompted.
3. Drag the downloaded YTKACE `.ipa` into Sideloadly.
4. Sign in with your Apple ID in Sideloadly and press **Start**.
5. Enable Developer Mode on the iPhone if iOS asks for it, then open the installed app.

A free Apple developer account typically gives a 7-day signing period; Sideloadly can refresh the app from the computer. A paid Apple Developer membership extends the signing period. See the official Sideloadly FAQ for current details.

## Important limits

- This is a Theos tweak project, not a normal Xcode app. It needs a macOS/Xcode build machine; Codemagic provides that cloud machine.
- A successful IPA build does not prove the channel button or seek behavior works in every YouTube release. Test both features on the target iPhone.
- The channel downloader reads the channel's Videos tab and excludes Shorts renderers. YouTube can change its private browse response format at any time.
- The Start Video At setting seeks when the new player's item is ready, even if YouTube restored a previous watch position. It still needs on-device testing because the YouTube playback callbacks are private implementation details.
