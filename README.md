<p align="center">
  <img src="assets/icon.png" alt="Linemeld icon" width="128" height="128">
</p>

# Linemeld

Convert newline lists to a single delimited line.

[![Latest release](https://img.shields.io/github/v/release/ernilambar/linemeld?style=flat&logo=github&label=release&color=007ec6)](https://github.com/ernilambar/linemeld/releases/latest)
[![CI](https://img.shields.io/github/actions/workflow/status/ernilambar/linemeld/check.yml?branch=main&style=flat&logo=github&label=CI)](https://github.com/ernilambar/linemeld/actions/workflows/check.yml)
![macOS 15 or later, Apple Silicon](https://img.shields.io/badge/macOS%2015%2B-Apple%20Silicon-007ec6?style=flat&logo=apple)
[![License](https://img.shields.io/github/license/ernilambar/linemeld?style=flat&label=License&color=007ec6)](LICENSE)

<p align="center">
  <img src="assets/screenshot.png" alt="Linemeld app window showing a newline list joined into a single pipe-delimited line" width="800">
</p>

## Features

- Live output preview with a count of valid lines and duplicates removed
- Copy the result with one click or `Cmd + Enter`
- Join with pipe, comma, semicolon, space, tab, new line, or any custom separator
- Split delimited text back into lines
- Removes duplicates by default; optionally quotes each item
- Sort A → Z, Z → A, or reverse the original order
- Drop a text file onto the window to load its lines
- Light, dark, and system appearance modes

## Install

Requires macOS 15 or later on Apple Silicon.

```sh
curl -fsSL https://raw.githubusercontent.com/ernilambar/linemeld/main/install.sh | sh
```

This installs the latest release to `/Applications`. To update, quit the app and run it again.

## Usage

1. Paste or type one value per line into the input box, or drop a UTF-8 text file (up to 8 MB) to replace its contents.
2. Choose a separator (**Pipe `|`** by default), or **Custom…** to type your own. To turn delimited text back into lines, switch from **Join** to **Split**. Line breaks always split, and quotes around items are kept.
3. Optionally pick a **Quotes** style or turn off **Remove duplicates** (on by default). Use **Sort** to change the order; sorting ignores case.
4. Check the live output preview and valid line count.
5. Click **Copy** or press `Cmd + Enter` to copy the output.
6. Choose **Edit → Clear Lines** or press `Cmd + K` to reset the input and output; `Cmd + Z` brings the lines back.
7. Open **Settings** with `Cmd + ,` to choose **System**, **Light**, or **Dark** appearance.

Separator characters inside a line are never escaped. With single quotes, embedded `'` is doubled (SQL style); with double quotes, embedded `"` and `\` are backslash-escaped (JSON style). Duplicates are matched exactly, including case, after trimming. Your input, join options, appearance choice, divider position, and window state are restored the next time the app opens.

## License

MIT © [Nilambar Sharma](https://nilambar.net/).
