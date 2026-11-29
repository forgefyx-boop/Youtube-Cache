#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS_DIR="$ROOT/ios/App/App"
RUNTIME="$IOS_DIR/PythonRuntime"
PYTHON_VERSION="3.11.9"
SUPPORT_URL="https://github.com/beeware/Python-Apple-support/releases/download/${PYTHON_VERSION}/Python-${PYTHON_VERSION}-iOS-support.b${PYTHON_VERSION##*.}.tar.gz"

echo "Preparing embedded Python + yt-dlp in $RUNTIME"
mkdir -p "$RUNTIME/python-resources"

if [ ! -d "$RUNTIME/Python.framework" ]; then
  tmp="$(mktemp -d)"
  curl -L "$SUPPORT_URL" -o "$tmp/python-ios.tar.gz"
  tar -xzf "$tmp/python-ios.tar.gz" -C "$RUNTIME"
  rm -rf "$tmp"
fi

PYBIN="$RUNTIME/Python.framework/bin/python3"
if [ ! -x "$PYBIN" ]; then
  echo "Expected host python at $PYBIN after extraction; check Python-Apple-support layout." >&2
  exit 1
fi

"$PYBIN" -m ensurepip --upgrade || true
"$PYBIN" -m pip install --no-cache-dir --target "$RUNTIME/python-resources" yt-dlp

echo "Python runtime prepared. It is packaged by the Xcode build as a folder reference/resource."
