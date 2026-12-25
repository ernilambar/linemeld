# Linemeld

Convert newline lists to a single delimited line.

[![Latest release](https://img.shields.io/github/v/release/ernilambar/linemeld?style=flat&logo=github&label=release&color=007ec6)](https://github.com/ernilambar/linemeld/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/ernilambar/linemeld/check.yml?branch=main&style=flat&logo=github&label=CI)](https://github.com/ernilambar/linemeld/actions/workflows/check.yml)
![macOS 15 or later, Apple Silicon](https://img.shields.io/badge/macOS%2015%2B-Apple%20Silicon-007ec6?style=flat&logo=apple)
[![License](https://img.shields.io/github/license/ernilambar/linemeld?style=flat&label=License&color=007ec6)](LICENSE)

## Features

- Live output preview with a count of valid lines and duplicates removed
- Copy the result with one click or `Cmd + Enter`
- Handles Unix and Windows line endings; trims lines and ignores empty ones while preserving order
- Join with pipe, comma, semicolon, space, tab, or any custom separator
- Removes duplicates by default; optionally quotes each item
- Remembers input, join options, appearance, divider position, and window state between launches
- Light, dark, and system appearance modes
- Runs entirely locally with no network requests, using a free loopback port per launch so instances do not conflict

## Install

Requires macOS 15 or later on Apple Silicon.

1. Download `Linemeld-macos-arm64.zip` from the [latest release](https://github.com/ernilambar/linemeld/releases/latest) and unzip it.
2. Move `Linemeld.app` to `/Applications` and open it.
3. The app is not notarized, so macOS blocks the first launch. Open **System Settings → Privacy & Security**, click **Open Anyway** next to the Linemeld message, and confirm.

Or clear the quarantine flag before the first launch:

```sh
xattr -dr com.apple.quarantine /Applications/Linemeld.app
```

## Usage

1. Paste or type one value per line into the input box.
2. Choose a separator (**Pipe `|`** by default), or **Custom…** to type your own.
3. Optionally pick a **Quotes** style or turn off **Remove duplicates** (on by default).
4. Check the live output preview and valid line count.
5. Click **Copy** or press `Cmd + Enter` to copy the output.
6. Click **Clear** to reset the input and output; `Cmd + Z` brings the lines back.
7. Open **Settings** with `Cmd + ,` to choose **System**, **Light**, or **Dark** appearance.

Separator characters inside a line are never escaped. With single quotes, embedded `'` is doubled (SQL style); with double quotes, embedded `"` and `\` are backslash-escaped (JSON style). Duplicates are matched exactly, including case, after trimming. Your input, join options, appearance choice, divider position, and window state are restored the next time the app opens.

## License

MIT © [Nilambar Sharma](https://nilambar.net/).
