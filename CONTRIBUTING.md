# Contributing to Linemeld

Thanks for improving Linemeld. It is a local macOS utility (Apple Silicon, macOS 15+): a Svelte 5 frontend served by a Blood backend that also hosts a native WKWebView window.

All processing stays local to the machine: the backend listens on the loopback interface only. The app targets macOS 15+ on Apple Silicon (arm64).

## Architecture

- **Frontend** (`src/`): Svelte 5 SPA. Sends input and join options to the backend and handles UI state and clipboard copy.
- **Backend** (`backend/`): Blood package. Serves the built frontend from `dist/`, exposes `/api/transform`, `/api/input`, `/api/settings`, `/api/state`, and `/api/health` on `127.0.0.1`, and opens a native window through WKWebView.

Stack: Svelte 5 (runes) · Vite · TypeScript · Tailwind CSS v4 · Vitest · Blood (HTTP server, JSON, WKWebView FFI)

## Prerequisites

- macOS 15+ on Apple Silicon
- Xcode Command Line Tools 16.3 or newer (Clang)
- Node.js 20.19+ (or 22.12+ / 24+)
- pnpm 12+ (the repository uses `pnpm-lock.yaml`; do not commit npm or yarn lockfiles)
- Blood v0.0.23+ (`curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh && sh install.sh`, then add `$HOME/.blood/bin` to `PATH`)

## Setup

```sh
export PATH="$HOME/.blood/bin:$PATH"   # Blood toolchain installed in Prerequisites
pnpm install
pnpm build
pnpm backend   # Blood backend on a free loopback port (HTTP only)
pnpm dev       # Vite dev server at http://localhost:5173, proxies /api to the running backend
```

By default the backend binds an OS-assigned free loopback port, so parallel instances do not conflict. `pnpm backend` writes that port to `.backend-port` for the Vite dev proxy; start either process first. Set `APP_PORT` in both terminals to force a fixed port (for example `APP_PORT=18080`), or set `APP_BACKEND_URL` for the Vite proxy target.

For a single-process desktop run during development:

```sh
APP_DIST=dist backend/build/linemeld   # after (cd backend && blood build -o build/linemeld)
```

Backend flags: `--no-window` serves HTTP only until interrupted; `--port N` picks a fixed port (default: OS-assigned free port). Environment overrides: `APP_PORT`, `APP_PORT_FILE` (write the bound port for tooling), `APP_DIST`, `APP_DATA_DIR`.

## Building the app locally

```sh
export PATH="$HOME/.blood/bin:$PATH"
pnpm app:build
open release/Linemeld.app
```

`pnpm app:build` runs `scripts/build-app.sh`, which:

1. Builds the Svelte frontend into `dist/`.
2. Compiles the Blood backend and WKWebView native shell.
3. Assembles `release/Linemeld.app` with `CFBundleIdentifier` `net.nilambar.linemeld`, copying `dist/`, `assets/icon.icns`, `packaging/macos/Credits.html`, `LICENSE`, and `packaging/macos/Info.plist`, then stamps the `version` from `package.json` into `CFBundleShortVersionString`.
4. Ad-hoc signs the bundle and writes `release/Linemeld-macos-arm64.zip`.

Both outputs live in `release/`, which is gitignored. To regenerate the icon, run `sh scripts/make-icon.sh` (the icon masters are `assets/icon.svg` and `assets/icon-small.svg` for 16 and 32 px). It updates `assets/icon.icns` and `assets/icon.png`, plus `assets/icon-128.png` for the README.

The minimum system version is macOS 15.0 (`LSMinimumSystemVersion` in `packaging/macos/Info.plist`). `package.json` is the single source for the app version: `build-app.sh` stamps it into `CFBundleShortVersionString`.

To install the freshly built app in `/Applications` and relaunch it (replacing any running copy):

```sh
pnpm app:dev
```

`scripts/dev.sh` builds the bundle, stops any running `/Applications/Linemeld.app`, copies the new bundle with `ditto`, registers it with LaunchServices, and opens it. Set `APP_DIR` to install into another writable directory.

## Scripts

| Command | Purpose |
| --- | --- |
| `pnpm dev` | Start the Vite dev server (proxies `/api` to the backend) |
| `pnpm backend` | Build the frontend and run the Blood backend without a window |
| `pnpm test` | Run the Vitest frontend tests |
| `pnpm check` | Type-check Svelte and TypeScript (`svelte-check`) |
| `pnpm build` | Production frontend build to `dist/` |
| `pnpm app:build` | Package `release/Linemeld.app` and `release/Linemeld-macos-arm64.zip` |
| `pnpm app:dev` | Build, install to `/Applications/Linemeld.app`, and open it |
| `(cd backend && blood check)` | Type-check the Blood backend |
| `(cd backend && blood test)` | Run the Blood transform tests |
| `sh scripts/make-icon.sh` | Regenerate `assets/icon.icns`, `assets/icon.png`, and `assets/icon-128.png` from the SVG masters |
| `scripts/check-version.sh vX.Y.Z` | Verify a release tag matches the `version` in `package.json` |

No linter or formatter is configured. Match the existing style: 2-space indentation, single quotes, semicolons, and Tailwind utility classes.

## Making changes

- Parsing/joining behavior lives in `backend/transform.blood`. Keep it pure (no HTTP, filesystem, or native calls) and update `backend/transform_tests.blood` when behavior changes.
- `src/lib/transform.ts` is only an API client for `POST /api/transform`; update `src/lib/transform.test.ts` when its request/response contract changes.
- `src/lib/persistence.ts` loads and saves input through `/api/input`; update `src/lib/persistence.test.ts` when that contract changes.
- Persisted input is stored in `~/Library/Application Support/Linemeld/input.txt` by `backend/input_store.blood`. Use `APP_DATA_DIR` to point development runs at a temporary directory.
- Persisted settings are stored as JSON in `~/Library/Application Support/Linemeld/settings.json` by `backend/settings_store.blood`; update `backend/settings_store_tests.blood` when that behavior changes.
- Persisted window frames and maximized state are stored as JSON in `~/Library/Application Support/Linemeld/window.json` by `backend/window_state.blood`; update `backend/window_state_tests.blood` when that behavior changes.
- HTTP routes and static serving live in `backend/app.blood`; startup and window wiring live in `backend/main.blood`.
- `src/lib/about.ts` holds the app name and tagline shown in the UI header.
- `src/lib/settings.ts` resolves the appearance preference, talks to `GET/PUT /api/settings`, and toggles the `.light` class that switches the color variables in `src/app.css`; update `src/lib/settings.test.ts` when that behavior changes.
- `src/lib/state.ts` loads and saves the join options and divider position through `GET/PUT /api/state`; update `src/lib/state.test.ts` when that behavior changes.
- Native window code lives in `backend/native/webview_mac.m` (Objective-C) against `backend/native/shell_native.h`. It restores and captures the window frame and maximized state, hands external links to the default browser through the WKWebView navigation delegate, and adds About and Settings items to the native app menu.
- UI, state, and interactions live in `src/App.svelte` and use Svelte 5 runes (`$state`, `$derived`, `$effect`).
- If you change user-visible behavior, update `README.md` to match.

## API

`POST /api/transform` accepts JSON `{ "input": string, "separator": string, "quote": "none" | "single" | "double", "dedupe": boolean }` and returns `{ "lines": string[], "count": number, "removed": number, "output": string }`.

- Omitted options default to `"|"`, `"none"`, and `true`. `lines` and `count` reflect deduplication; `lines` are unquoted; `removed` is the number of duplicates dropped.
- Unsupported quote style: `400` with `{ "error": "..." }`.
- Invalid JSON or wrong field types: `422` with an `application/problem+json` body.
- Requests larger than 16 MiB are rejected with `413`.
- `GET /api/health` returns `{ "ok": true }`.
- Requests with a non-loopback `Host`, or an `Origin` that is not `http://` on `127.0.0.1` or `localhost`, are rejected with `403`.
- `GET /api/input` returns `{ "input": string }` from the local store (empty when nothing is saved); an unreadable file returns `500`.
- `PUT /api/input` (or `POST /api/input` for `sendBeacon`) with `{ "input": string }` atomically saves the text and returns `204`; invalid bodies return `422`, write failures return `500`.
- `GET /api/settings` returns `{ "appearance": "system" | "light" | "dark" }` from `settings.json` (missing, malformed, or unsupported values fall back to defaults).
- `PUT /api/settings` (or `POST /api/settings` for `sendBeacon`) with the same shape atomically saves the settings JSON and returns `204`; omitted fields are saved as defaults, unsupported appearance values return `400`, invalid bodies return `422`, write failures return `500`.
- `GET /api/state` returns `{ "separator": string, "quote": "none" | "single" | "double", "dedupe": boolean, "split": number }` from `state.json` (missing, malformed, or unsupported values fall back to defaults).
- `PUT /api/state` (or `POST /api/state` for `sendBeacon`) works like `/api/settings`; unsupported quote values or a `split` outside 20–80 return `400`.

## CI and release

CI uses two workflows:

- `.github/workflows/check.yml` — fast frontend checks on `ubuntu-latest`, then Blood backend checks and `pnpm app:build` on `macos-15` (path-filtered, draft PRs skipped, concurrent runs cancelled).
- `.github/workflows/release.yml` — runs on `v*` tags only, verifies the tag matches `package.json` via `scripts/check-version.sh`, builds the app on `macos-15`, and creates the GitHub release with `Linemeld-macos-arm64.zip`.

### Cutting a release

Ship `release/Linemeld-macos-arm64.zip`. To cut a release, bump `version` in `package.json`, add a matching `CHANGELOG.md` entry (it becomes the release body; check it with `npx @nilambar/flatlog@3.2.0 validate X.Y.Z`), commit, then push a matching `vX.Y.Z` tag. For web development only, `pnpm build` produces `dist/`, but the app requires the Blood API at `/api/transform`; static files alone are not functional.

## Before opening a pull request

Run the full quality gate locally and make sure every command exits 0:

```sh
pnpm test
pnpm check
pnpm build
(cd backend && blood check && blood test)
```

For packaging, native-shell, or manifest changes, also run `pnpm app:build` and confirm the produced app starts. Describe the behavior change and how you verified it. Keep pull requests focused.
