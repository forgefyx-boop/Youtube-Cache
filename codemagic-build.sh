#!/usr/bin/env bash
set -euo pipefail

ROOT="${CM_BUILD_DIR:-$PWD}"
cd "$ROOT"

: "${YOUTUBE_IPA_URL:?Add YOUTUBE_IPA_URL in Codemagic Environment variables. It must be a direct download link to a compatible, decrypted YouTube IPA you are allowed to use.}"

SOURCE_ARCHIVE="$ROOT/YTKACE-source.zip"
SOURCE_DIR="$ROOT/ytkace-source"
THEOS_DIR="$ROOT/.theos"
ARTIFACTS="$ROOT/artifacts"
DEB_ROOT="$ROOT/deb-root"
EXT_DIR="$ROOT/safari-extension"
BASE_IPA="$ROOT/YouTube-base.ipa"

for required in "$SOURCE_ARCHIVE" "$ROOT/codemagic.yaml"; do
  if [[ ! -f "$required" ]]; then
    echo "Required upload file is missing: $required" >&2
    exit 1
  fi
done

command -v xcodebuild >/dev/null
command -v xcrun >/dev/null
command -v brew >/dev/null
command -v python3 >/dev/null

rm -rf "$SOURCE_DIR" "$DEB_ROOT" "$EXT_DIR" "$ARTIFACTS"
mkdir -p "$SOURCE_DIR" "$ARTIFACTS"

# Extract the source archive without allowing paths to escape the build folder.
python3 - "$SOURCE_ARCHIVE" "$SOURCE_DIR" <<'PY'
import pathlib
import sys
import zipfile

archive_path = pathlib.Path(sys.argv[1])
target = pathlib.Path(sys.argv[2]).resolve()
with zipfile.ZipFile(archive_path) as archive:
    for item in archive.infolist():
        name = pathlib.PurePosixPath(item.filename)
        if name.is_absolute() or ".." in name.parts:
            raise SystemExit(f"Unsafe path in source archive: {item.filename}")
        destination = (target / pathlib.Path(*name.parts)).resolve()
        if target != destination and target not in destination.parents:
            raise SystemExit(f"Unsafe path in source archive: {item.filename}")
    archive.extractall(target)

if not (target / "Makefile").is_file() or not (target / "control").is_file():
    raise SystemExit("YTKACE-source.zip must contain the project files at its top level (Makefile and control).")
print("Source archive extracted and checked.")
PY

# Tests cover the repository's Python Mach-O and plist helper scripts.
python3 -m unittest discover -s "$SOURCE_DIR/Tests" -v

# Install the macOS tools used by the project's existing Theos/repack scripts.
brew install dpkg ldid xz
export PATH="$(brew --prefix)/bin:$PATH"
export THEOS="$THEOS_DIR"

# Theos requires full Xcode on macOS. Codemagic's xcode: latest image provides it.
if [[ ! -f "$THEOS/makefiles/common.mk" ]]; then
  bash -c "$(curl -fsSL https://raw.githubusercontent.com/roothide/theos/master/bin/install-theos)"
fi
if [[ ! -f "$THEOS/makefiles/common.mk" ]]; then
  echo "Theos installation did not create makefiles/common.mk." >&2
  exit 1
fi

# Compile a rootless package, matching the project's existing IPA workflow.
cd "$SOURCE_DIR"
make clean
make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless DISABLE_ROOTLESS_COMPAT_WARNING=1

DEB_FILE="$(find "$SOURCE_DIR/packages" -maxdepth 1 -type f -name '*.deb' -print -quit)"
if [[ -z "$DEB_FILE" ]]; then
  echo "Theos completed without producing a .deb package." >&2
  exit 1
fi
TWEAK_VERSION="$(awk '/^Version:/ {print $2; exit}' "$SOURCE_DIR/control")"
cp "$DEB_FILE" "$ARTIFACTS/YTKACE_${TWEAK_VERSION}_rootless.deb"

mkdir -p "$DEB_ROOT"
dpkg-deb -x "$DEB_FILE" "$DEB_ROOT"
DYLIB="$(find "$DEB_ROOT" -type f -name 'YTKACE.dylib' -print -quit)"
if [[ -z "$DYLIB" ]]; then
  echo "Could not find YTKACE.dylib inside the built rootless package." >&2
  exit 1
fi

# Download and inspect the user-supplied base IPA.
curl --fail --location --retry 3 --retry-delay 3 --connect-timeout 30 \
  "$YOUTUBE_IPA_URL" --output "$BASE_IPA"
python3 - "$BASE_IPA" <<'PY'
import plistlib
import sys
import zipfile

path = sys.argv[1]
try:
    with zipfile.ZipFile(path) as archive:
        bad = archive.testzip()
        if bad:
            raise SystemExit(f"The supplied IPA contains a damaged file: {bad}")
        apps = [n for n in archive.namelist()
                if n.startswith("Payload/") and n.endswith(".app/Info.plist")]
        if len(apps) != 1:
            raise SystemExit("Expected one Payload/*.app/Info.plist in the supplied IPA.")
        info = plistlib.loads(archive.read(apps[0]))
        bundle_id = info.get("CFBundleIdentifier", "")
        version = info.get("CFBundleShortVersionString", "unknown")
        minimum = info.get("MinimumOSVersion", "not listed")
        if bundle_id != "com.google.ios.youtube":
            raise SystemExit(f"Expected YouTube bundle ID com.google.ios.youtube, got {bundle_id!r}.")
        executable = info.get("CFBundleExecutable")
        if not executable:
            raise SystemExit("The supplied app Info.plist has no CFBundleExecutable value.")
        if f"Payload/{apps[0].split('/')[1]}/{executable}" not in archive.namelist():
            raise SystemExit("The YouTube executable listed in Info.plist is missing from the IPA.")
except zipfile.BadZipFile:
    raise SystemExit("YOUTUBE_IPA_URL did not return an IPA/ZIP file. Use a direct download URL.")
print(f"YouTube IPA verified: version={version}, minimum_iOS={minimum}")
PY
YOUTUBE_VERSION="$(python3 - "$BASE_IPA" <<'PY'
import plistlib, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as archive:
    app_info = next(n for n in archive.namelist() if n.startswith("Payload/") and n.endswith(".app/Info.plist"))
    print(plistlib.loads(archive.read(app_info)).get("CFBundleShortVersionString", "unknown"))
PY
)"

# Build the optional Safari extension, then inject the tweak into the YouTube app.
bash "$SOURCE_DIR/Scripts/build-safari-extension.sh" "$EXT_DIR" iphoneos
SAFARI_EXTENSION_APPEX="$EXT_DIR/OpenInYTKACE.appex" \
  bash "$SOURCE_DIR/Scripts/sideload-repack.sh" \
    "$BASE_IPA" "$DYLIB" \
    "$ARTIFACTS/YTKACE_${TWEAK_VERSION}_YouTube_iOS17Plus_${YOUTUBE_VERSION}.ipa"

FINAL_IPA="$ARTIFACTS/YTKACE_${TWEAK_VERSION}_YouTube_iOS17Plus_${YOUTUBE_VERSION}.ipa"
bash "$SOURCE_DIR/Tools/verify-artifacts.sh" "$DYLIB" "$FINAL_IPA"

cat > "$ARTIFACTS/build-info.txt" <<INFO
YTKACE version: $TWEAK_VERSION
YouTube base version: $YOUTUBE_VERSION
Package: rootless tweak injected into YouTube IPA
Custom features: channel downloads (regular videos only); Start Video At (seeks to the configured time even when YouTube restored a prior watch position)
Signing: ad-hoc bundle signing for repackaging; use Sideloadly or another supported sideloader to sign for your device
Validation: Python tests and IPA structure checks completed; runtime behavior still requires testing on an iPhone
INFO

shasum -a 256 "$FINAL_IPA" "$ARTIFACTS/YTKACE_${TWEAK_VERSION}_rootless.deb" > "$ARTIFACTS/SHA256SUMS.txt"

echo "Build finished. IPA artifact: $FINAL_IPA"
