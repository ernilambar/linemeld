# Linelet

A fast, keyboard-first utility that converts a newline-separated list into a single-line string delimited by `|` or `,`. Linelet is a native macOS app for Apple Silicon.

All processing stays local to your machine. Nothing is sent over the network.

## Requirements

- macOS 15 or later on Apple Silicon (arm64)

## Behavior

- Paste or type one value per line into the input box. The output preview updates live.
- Each line is trimmed (leading/trailing whitespace removed, matching JavaScript `String.prototype.trim`); empty and whitespace-only lines are ignored; order and duplicates are preserved.
- Handles both Unix (`\n`) and Windows (`\r\n`) line endings.
- Toggle the separator between **Pipe `|`** (default) and **Comma `,`**.
- The badge shows the count of valid (non-empty) lines, or `Unavailable` if the backend cannot be reached.
- **Copy** copies the output to the clipboard (disabled when the output is empty) and shows "Copied!" for 2 seconds. A failed clipboard write shows "Copy failed".
- `Cmd + Enter` copies the output from anywhere in the window. With empty output it does nothing (and never inserts a newline).
- **Clear** empties the input and output and refocuses the input. The selected separator is kept.
- **About Linelet** in the native app menu opens the standard macOS About panel. Links to external sites open in the default browser.
- **Settings** (or `Cmd + ,`, or **Settings…** in the native app menu) opens the settings panel. Appearance can be **System** (follows macOS, the default), **Light**, or **Dark**; the choice applies immediately.

Values are joined as-is: separator characters inside a line are not escaped or quoted.

Your input is saved locally as you type and restored the next time the app opens. The appearance setting and the window's size, position, and maximized state are also remembered between launches. These are stored in `~/Library/Application Support/Linelet/` (`input.txt`, `settings.json`, `window.json`). A saved window frame that is no longer on any connected display is centered on the main screen.

The clipboard API requires a secure context; `http://127.0.0.1` qualifies.

## License

MIT © [Nilambar Sharma](https://nilambar.net/).

For development setup, architecture, API reference, and release details, see [`CONTRIBUTING.md`](CONTRIBUTING.md).
