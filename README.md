# Linelet

A fast, keyboard-first utility that converts a newline-separated list into a single-line string delimited by `|` or `,`. It ships as a native macOS app for Apple Silicon with a Svelte frontend and a [Blood](https://github.com/anomalyco/blood) backend.

## Architecture

- **Frontend** (`src/`): Svelte 5 SPA. Sends input and separator to the backend and handles UI state and clipboard copy.
- **Backend** (`backend/`): Blood package. Serves the built frontend from `dist/`, exposes `/api/transform`, `/api/input`, `/api/settings`, and `/api/health` on `127.0.0.1`, and opens a native window through WKWebView.

All processing stays local to the machine: the backend listens on the loopback interface only. The app targets macOS 15+ on Apple Silicon (arm64).

## Behavior

- Paste or type one value per line into the input box. The output preview updates live.
- Each line is trimmed (leading/trailing whitespace removed, matching JavaScript `String.prototype.trim`); empty and whitespace-only lines are ignored; order and duplicates are preserved.
- Handles both Unix (`\n`) and Windows (`\r\n`) line endings.
- Toggle the separator between **Pipe `|`** (default) and **Comma `,`**.
- The badge shows the count of valid (non-empty) lines, or `Unavailable` if the backend cannot be reached.
- **Copy** copies the output to the clipboard (disabled when the output is empty) and shows "Copied!" for 2 seconds. A failed clipboard write shows "Copy failed".
- `Cmd + Enter` copies the output from anywhere in the window. With empty output it does nothing (and never inserts a newline).
- **Clear** empties the input and output and refocuses the input. The selected separator is kept.
- **About** opens a dialog showing the app name, version, platform, and stack. The native app menu also has **About Linelet**, which opens the standard macOS About panel, and links to external sites open in the default browser.
- **Settings** (or `Cmd + ,`, or **Settings…** in the native app menu) opens the settings panel. Appearance can be **System** (follows macOS, the default), **Light**, or **Dark**; the choice applies immediately and is persisted as JSON in `<data dir>/settings.json` (`~/Library/Application Support/Linelet/settings.json`; override the directory with `LINELET_DATA_DIR`).
- Input text is saved locally as you type and restored the next time the app opens (`~/Library/Application Support/Linelet/input.txt`; override the directory with `LINELET_DATA_DIR`).
- The window's size, position, and maximized state are saved on close in `~/Library/Application Support/Linelet/window.json` (override with `LINELET_DATA_DIR`). The next launch restores the frame and reopens the window maximized if it was maximized; a saved frame that is no longer on any connected display is centered on the main screen.

Values are joined as-is: separator characters inside a line are not escaped or quoted.

The clipboard API requires a secure context; `http://127.0.0.1` qualifies.

## API

`POST /api/transform` accepts JSON `{ "input": string, "separator": "|" | "," }` and returns `{ "lines": string[], "count": number, "output": string }`.

- Unsupported separator: `400` with `{ "error": "..." }`.
- Invalid JSON or wrong field types: `422` with an `application/problem+json` body.
- Requests larger than 16 MiB are rejected with `413`.
- `GET /api/health` returns `{ "ok": true }`.
- `GET /api/input` returns `{ "input": string }` from the local store.
- `PUT /api/input` (or `POST /api/input` for `sendBeacon`) with `{ "input": string }` atomically saves the text and returns `204`; invalid bodies return `422`, write failures return `500`.
- `GET /api/settings` returns `{ "appearance": "system" | "light" | "dark" }` from `settings.json` (defaults to `system` when missing, malformed, or unsupported).
- `PUT /api/settings` (or `POST /api/settings` for `sendBeacon`) with `{ "appearance": "system" | "light" | "dark" }` atomically saves the settings JSON and returns `204`; unsupported appearance values return `400`, invalid bodies return `422`, write failures return `500`.

## Development

Prerequisites:

- macOS 15+ on Apple Silicon
- Xcode Command Line Tools 16.3 or newer (Clang)
- Node.js 20.19+ (or 22.12+ / 24+), pnpm 12+
- Blood v0.0.23+ (`curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh && sh install.sh`, then add `$HOME/.blood/bin` to `PATH`)

```sh
pnpm install   # install frontend dependencies
pnpm dev       # Vite dev server at http://localhost:5173 (proxies /api to :8080)
pnpm backend   # build dist/ and run the Blood backend on http://127.0.0.1:8080 without a window
pnpm test      # run frontend API-client tests (Vitest)
pnpm check     # type-check Svelte + TypeScript (svelte-check)
pnpm build     # production frontend build to dist/
(cd backend && blood check && blood test)   # backend type-check and transform tests
```

Set `LINELET_PORT` in both terminals to use another backend port (for example `LINELET_PORT=18080 pnpm backend`), or set `LINELET_BACKEND_URL` for the Vite proxy target.

For a single-process desktop run during development:

```sh
LINELET_DIST=dist backend/build/linelet   # after (cd backend && blood build -o build/linelet)
```

Backend flags: `--no-window` serves HTTP only until interrupted; `--port N` picks a fixed port. Environment overrides: `LINELET_PORT`, `LINELET_DIST`, `LINELET_DATA_DIR`.

## Building the app

```sh
pnpm app:build
```

This builds the frontend, compiles the Blood backend with the WKWebView native shell, and produces:

- `release/Linelet.app` — ad-hoc signed app bundle (`Contents/MacOS/linelet` + `Contents/Resources/dist`)
- `release/Linelet-macos-arm64.zip` — distributable archive

To install the build into `/Applications` and relaunch it (useful for testing the Dock icon and clipboard from a real bundle), run `pnpm app:dev`. For contributor setup, local build details, tests, and the quality gate, see [`CONTRIBUTING.md`](CONTRIBUTING.md).

The minimum system version is macOS 15.0 (`LSMinimumSystemVersion` in `packaging/macos/Info.plist`). `package.json` is the single source for the app version: `build-app.sh` stamps it into `CFBundleShortVersionString` and Vite injects it into the frontend as `__APP_VERSION__`. The build bundles `assets/icon.icns`; the icon master is `assets/icon.svg`; regenerate the `.icns` and preview with `python3 scripts/make-icon.py`.

CI uses two workflows:

- `.github/workflows/check.yml` — fast frontend checks on `ubuntu-latest`, then Blood backend checks and `pnpm app:build` on `macos-15` (path-filtered, draft PRs skipped, concurrent runs cancelled).
- `.github/workflows/release.yml` — runs on `v*` tags or manual `workflow_dispatch`, verifies the tag matches `package.json` via `scripts/check-version.sh`, builds the app on `macos-15`, and creates or updates the GitHub release with `Linelet-macos-arm64.zip`.

## Deployment

Ship `release/Linelet-macos-arm64.zip`. To cut a release, bump `version` in `package.json`, commit, then push a matching `vX.Y.Z` tag (or run the Release workflow manually). For web development only, `pnpm build` produces `dist/`, but the app requires the Blood API at `/api/transform`; static files alone are not functional.

## Stack

Svelte 5 (runes) · Vite · TypeScript · Tailwind CSS v4 · Vitest · Blood (HTTP server, JSON, WKWebView FFI)
