#!/bin/sh
# Build the app, install it to /Applications, and relaunch it.
#
#   ./scripts/dev.sh
#
# Use this to test behavior that only works from an app bundle (Dock icon,
# LaunchServices, clipboard prompt). For hot-reload UI work, use `pnpm dev`
# and `pnpm backend` instead. The installed copy is replaced, so unsaved input
# in the running app is lost.
set -eu

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$ROOT"

APP_NAME=$(sed -n "s/^export const APP_NAME = '\(.*\)';$/\1/p" "$ROOT/src/lib/about.ts")
if [ -z "$APP_NAME" ]; then
  echo "dev: src/lib/about.ts has no APP_NAME" >&2
  exit 1
fi

SRC="$ROOT/release/$APP_NAME.app"
APP_DIR="${APP_DIR:-/Applications}"
DEST="$APP_DIR/$APP_NAME.app"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

pnpm app:build

if [ ! -d "$APP_DIR" ]; then
  echo "dev: missing $APP_DIR (set APP_DIR to an existing directory)" >&2
  exit 1
fi
if [ ! -w "$APP_DIR" ]; then
  echo "dev: $APP_DIR is not writable (set APP_DIR to a writable directory)" >&2
  exit 1
fi

if pkill -f "$DEST/Contents/MacOS/"; then
  while pgrep -f "$DEST/Contents/MacOS/" >/dev/null; do
    sleep 0.1
  done
fi

rm -rf "$DEST"
ditto "$SRC" "$DEST"

if [ -x "$LSREGISTER" ]; then
  "$LSREGISTER" -f "$DEST"
fi

echo "Installed build to $DEST"
open "$DEST"
