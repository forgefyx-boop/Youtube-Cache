#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PLUGIN_DIR="$ROOT/yt-dlp-capacitor"
FRAMEWORK_DIR="$PLUGIN_DIR/Python.xcframework"
APP_DIR="$PLUGIN_DIR/app"

# Python 3.11 remains supported by BeeWare's iOS support package.
# This release contains a real iOS XCFramework (not a runnable python3 executable).
SUPPORT_TAG="${PYTHON_IOS_SUPPORT_TAG:-3.11-b13}"
SUPPORT_VERSION="${PYTHON_IOS_SUPPORT_VERSION:-3.11.18}"
RELEASE_API="https://api.github.com/repos/beeware/Python-Apple-support/releases/tags/${SUPPORT_TAG}"

mkdir -p "$PLUGIN_DIR"

if [ ! -d "$FRAMEWORK_DIR" ]; then
  echo "Downloading Python iOS support ${SUPPORT_TAG}..."
  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT
  curl --fail --location --silent --show-error --retry 3 \
    -H 'Accept: application/vnd.github+json' \
    "$RELEASE_API" -o "$TMP_DIR/release.json"

  ASSET_URL="$(python3 - "$TMP_DIR/release.json" <<'PYJSON'
import json, sys
with open(sys.argv[1], encoding='utf-8') as f:
    release = json.load(f)
assets = [a for a in release.get('assets', [])
          if 'ios' in a.get('name', '').lower()
          and a.get('name', '').lower().endswith(('.tar.gz', '.tgz'))]
if not assets:
    raise SystemExit('No iOS .tar.gz asset was found in the Python support release.')
# Prefer the asset whose filename explicitly identifies the support package.
assets.sort(key=lambda a: ('support' not in a['name'].lower(), a['name']))
print(assets[0]['browser_download_url'])
PYJSON
)"

  curl --fail --location --silent --show-error --retry 3 \
    "$ASSET_URL" -o "$TMP_DIR/python-ios-support.tar.gz"
  mkdir -p "$TMP_DIR/extracted"
  tar -xzf "$TMP_DIR/python-ios-support.tar.gz" -C "$TMP_DIR/extracted"
  FOUND_FRAMEWORK="$(find "$TMP_DIR/extracted" -type d -name 'Python.xcframework' -print -quit)"
  if [ -z "$FOUND_FRAMEWORK" ]; then
    echo "Python.xcframework was not present in the downloaded iOS support archive." >&2
    exit 1
  fi
  rm -rf "$FRAMEWORK_DIR"
  ditto "$FOUND_FRAMEWORK" "$FRAMEWORK_DIR"
  echo "Prepared Python ${SUPPORT_VERSION} XCFramework."
else
  echo "Using cached Python.xcframework."
fi

# yt-dlp itself is pure Python. certifi provides a current CA bundle for HTTPS.
# Optional packages with native extensions are intentionally not installed as macOS wheels.
mkdir -p "$APP_DIR"
python3 -m pip install --disable-pip-version-check --no-compile --no-deps \
  --upgrade --target "$APP_DIR" yt-dlp certifi

if [ ! -f "$APP_DIR/yt_dlp/__init__.py" ] || [ ! -f "$APP_DIR/certifi/cacert.pem" ]; then
  echo "yt-dlp or its CA bundle was not installed into the iOS app package." >&2
  exit 1
fi

echo "Embedded Python runtime and yt-dlp package are ready."
