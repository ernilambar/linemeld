#!/bin/sh
# Install or update the app from the latest GitHub release.
#
#   curl -fsSL https://raw.githubusercontent.com/ernilambar/linemeld/main/install.sh | sh
#
# Set APP_DIR to install into a directory other than /Applications.
set -eu

APP_NAME="Linemeld"
REPO="ernilambar/linemeld"

fail() {
  echo "install: $1" >&2
  exit 1
}

# Everything runs from main so a partially downloaded script does nothing.
main() {
  [ "$(uname -s)" = "Darwin" ] || fail "only macOS is supported"
  # Not uname -m: it reports x86_64 when the shell runs under Rosetta.
  [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = "1" ] || fail "an Apple Silicon Mac is required"
  macos=$(sw_vers -productVersion)
  [ "${macos%%.*}" -ge 15 ] || fail "macOS 15 or later is required (found $macos)"

  app_dir="${APP_DIR:-/Applications}"
  dest="$app_dir/$APP_NAME.app"
  if [ ! -d "$app_dir" ] || [ ! -w "$app_dir" ]; then
    fail "$app_dir is not a writable directory (set APP_DIR to one)"
  fi

  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' EXIT
  trap 'exit 1' HUP INT TERM

  echo "Downloading $APP_NAME..."
  curl -fsSL --proto '=https' -o "$tmp/app.zip" \
    "https://github.com/$REPO/releases/latest/download/$APP_NAME-macos-arm64.zip" ||
    fail "download failed"
  ditto -x -k "$tmp/app.zip" "$tmp" || fail "could not unpack the download"
  codesign --verify --deep --strict "$tmp/$APP_NAME.app" || fail "the downloaded app is damaged"

  if pgrep -f "$dest/Contents/MacOS/" >/dev/null; then
    fail "$APP_NAME is running; quit it and try again"
  fi

  rm -rf "$dest"
  mv "$tmp/$APP_NAME.app" "$dest"

  version=$(plutil -extract CFBundleShortVersionString raw "$dest/Contents/Info.plist")
  echo "Installed $APP_NAME $version to $dest"
}

main
