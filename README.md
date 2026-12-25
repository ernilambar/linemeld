# Linelet

A fast, keyboard-first utility that converts a newline-separated list into a single-line string delimited by `|` or `,`. Linelet is a native macOS app for Apple Silicon.

All processing stays local to your machine. Nothing is sent over the network.

[![Latest release](https://img.shields.io/github/v/release/ernilambar/linelet?style=flat&logo=github&label=release&color=007ec6)](https://github.com/ernilambar/linelet/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/ernilambar/linelet/check.yml?branch=main&style=flat&logo=github&label=CI)](https://github.com/ernilambar/linelet/actions/workflows/check.yml)
![macOS 15 or later, Apple Silicon](https://img.shields.io/badge/macOS%2015%2B-Apple%20Silicon-007ec6?style=flat&logo=apple)
[![License](https://img.shields.io/github/license/ernilambar/linelet?style=flat&label=License&color=007ec6)](LICENSE)

## Features

- Convert a newline-separated list into a single-line string delimited by `|` or `,`
- Live output preview with a count of valid lines
- Copy the result with one click or `Cmd + Enter`
- Handles Unix and Windows line endings; trims lines and ignores empty ones while preserving order and duplicates
- Remembers input, appearance, and window state between launches
- Light, dark, and system appearance modes
- Runs entirely locally with no network requests

## Usage

1. Paste or type one value per line into the input box.
2. Choose **Pipe `|`** (default) or **Comma `,`** as the separator.
3. Check the live output preview and valid line count.
4. Click **Copy** or press `Cmd + Enter` to copy the output.
5. Click **Clear** to reset the input and output.
6. Open **Settings** with `Cmd + ,` to choose **System**, **Light**, or **Dark** appearance.

Values are joined as-is; separator characters inside a line are not escaped or quoted. Your input, appearance choice, and window state are restored the next time the app opens.

## License

MIT © [Nilambar Sharma](https://nilambar.net/).
