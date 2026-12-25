#!/bin/sh
# Builds the Svelte frontend and packages it with the Blood backend/native shell
# into release/Linelet.app and release/Linelet-macos-arm64.zip.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "build-app: only macOS 15+ on Apple Silicon is supported" >&2
  exit 1
fi
if [ "$(uname -m)" != "arm64" ]; then
  echo "build-app: only Apple Silicon (arm64) Macs are supported" >&2
  exit 1
fi
MACOS_MAJOR=$(sw_vers -productVersion | cut -d. -f1)
if [ "$MACOS_MAJOR" -lt 15 ]; then
  echo "build-app: macOS 15 or newer is required (found $(sw_vers -productVersion))" >&2
  exit 1
fi
if ! command -v blood >/dev/null 2>&1; then
  echo "build-app: blood not found on PATH (install: https://github.com/anomalyco/blood)" >&2
  exit 1
fi
if ! command -v pnpm >/dev/null 2>&1; then
  echo "build-app: pnpm not found on PATH" >&2
  exit 1
fi

VERSION=$(sed -n 's/^[[:space:]]*"version":[[:space:]]*"\([^"]*\)".*/\1/p' "$ROOT/package.json" | head -n1)
if [ -z "$VERSION" ]; then
  echo "build-app: package.json has no version" >&2
  exit 1
fi

ICON="$ROOT/assets/icon.icns"
if [ ! -f "$ICON" ]; then
  if ! command -v python3 >/dev/null 2>&1; then
    echo "build-app: assets/icon.icns is missing and python3 is required to generate it" >&2
    exit 1
  fi
  python3 "$ROOT/scripts/make-icon.py"
fi

RELEASE="$ROOT/release"
mkdir -p "$RELEASE"

pnpm build

BIN="$RELEASE/linelet-macos-arm64"
(cd "$ROOT/backend" && blood build -o "$BIN")

APP="$RELEASE/Linelet.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/linelet"
rm -f "$BIN"
cp -R "$ROOT/dist" "$APP/Contents/Resources/dist"
cp "$ICON" "$APP/Contents/Resources/icon.icns"
cp "$ROOT/packaging/macos/Credits.html" "$APP/Contents/Resources/Credits.html"
cp "$ROOT/LICENSE" "$APP/Contents/Resources/LICENSE"
cp "$ROOT/packaging/macos/Info.plist" "$APP/Contents/Info.plist"
/usr/bin/plutil -replace CFBundleShortVersionString -string "$VERSION" "$APP/Contents/Info.plist"

if ! codesign --force --deep --sign - "$APP" >/dev/null 2>&1; then
  echo "build-app: ad-hoc codesign failed; app can still run locally" >&2
fi

ZIP="$RELEASE/Linelet-macos-arm64.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"

echo "Built $APP"
echo "Built $ZIP"
