# Contributing to Linelet

Thanks for improving Linelet. It is a local macOS utility (Apple Silicon, macOS 15+): a Svelte 5 frontend served by a Blood backend that also hosts a native WKWebView window.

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
pnpm backend   # Blood backend on http://127.0.0.1:8080 (HTTP only)
pnpm dev       # Vite dev server at http://localhost:5173, proxies /api to :8080
```

Set `LINELET_PORT` in both terminals to use another backend port.

## Building the app locally

```sh
export PATH="$HOME/.blood/bin:$PATH"
pnpm app:build
open release/Linelet.app
```

`pnpm app:build` runs `scripts/build-app.sh`, which:

1. Builds the Svelte frontend into `dist/`.
2. Compiles the Blood backend and WKWebView native shell.
3. Assembles `release/Linelet.app` with `CFBundleIdentifier` `net.nilambar.linelet`, copying `dist/`, `assets/icon.icns`, `packaging/macos/Credits.html`, `LICENSE`, and `packaging/macos/Info.plist`, then stamps the `version` from `package.json` into `CFBundleShortVersionString`.
4. Ad-hoc signs the bundle and writes `release/Linelet-macos-arm64.zip`.

Both outputs live in `release/`, which is gitignored. To regenerate the icon, run `python3 scripts/make-icon.py`.

To install the freshly built app in `/Applications` and relaunch it (replacing any running copy):

```sh
pnpm app:dev
```

`scripts/dev.sh` builds the bundle, stops any running `/Applications/Linelet.app`, copies the new bundle with `ditto`, registers it with LaunchServices, and opens it. Set `LINELET_APP_DIR` to install into another writable directory.

## Scripts

| Command | Purpose |
| --- | --- |
| `pnpm dev` | Start the Vite dev server (proxies `/api` to the backend) |
| `pnpm backend` | Build the frontend and run the Blood backend without a window |
| `pnpm test` | Run the Vitest frontend tests |
| `pnpm check` | Type-check Svelte and TypeScript (`svelte-check`) |
| `pnpm build` | Production frontend build to `dist/` |
| `pnpm app:build` | Package `release/Linelet.app` and `release/Linelet-macos-arm64.zip` |
| `pnpm app:dev` | Build, install to `/Applications/Linelet.app`, and open it |
| `(cd backend && blood check)` | Type-check the Blood backend |
| `(cd backend && blood test)` | Run the Blood transform tests |
| `python3 scripts/make-icon.py` | Regenerate `assets/icon.icns` and `assets/icon.png` from `assets/icon.svg` |
| `scripts/check-version.sh vX.Y.Z` | Verify a release tag matches the `version` in `package.json` |

No linter or formatter is configured. Match the existing style: 2-space indentation, single quotes, semicolons, and Tailwind utility classes.

## Making changes

- Parsing/joining behavior lives in `backend/transform.blood`. Keep it pure (no HTTP, filesystem, or native calls) and update `backend/transform_tests.blood` when behavior changes.
- `src/lib/transform.ts` is only an API client for `POST /api/transform`; update `src/lib/transform.test.ts` when its request/response contract changes.
- `src/lib/persistence.ts` loads and saves input through `/api/input`; update `src/lib/persistence.test.ts` when that contract changes.
- Persisted input is stored in `~/Library/Application Support/Linelet/input.txt` by `backend/input_store.blood`. Use `LINELET_DATA_DIR` to point development runs at a temporary directory.
- Persisted settings are stored as JSON in `~/Library/Application Support/Linelet/settings.json` by `backend/settings_store.blood`; update `backend/settings_store_tests.blood` when that behavior changes.
- Persisted window frames and maximized state are stored as JSON in `~/Library/Application Support/Linelet/window.json` by `backend/window_state.blood`; update `backend/window_state_tests.blood` when that behavior changes.
- HTTP routes and static serving live in `backend/app.blood`; startup and window wiring live in `backend/main.blood`.
- `src/lib/about.ts` holds the app name and tagline shown in the UI header.
- `src/lib/settings.ts` resolves the appearance preference, talks to `GET/PUT /api/settings`, and toggles the `.light` class defined by the Tailwind `light:` variant in `src/app.css`; update `src/lib/settings.test.ts` when that behavior changes.
- Native window code lives in `backend/native/webview_mac.m` (Objective-C) against `backend/native/linelet_native.h`. It restores and captures the window frame and maximized state, hands external links to the default browser through the WKWebView navigation delegate, and adds About and Settings items to the native app menu.
- UI, state, and interactions live in `src/App.svelte` and use Svelte 5 runes (`$state`, `$derived`, `$effect`).
- If you change user-visible behavior, update `README.md` to match.

## Before opening a pull request

Run the full quality gate locally and make sure every command exits 0:

```sh
pnpm test
pnpm check
pnpm build
(cd backend && blood check && blood test)
```

For packaging, native-shell, or manifest changes, also run `pnpm app:build` and confirm the produced app starts. Describe the behavior change and how you verified it. Keep pull requests focused.
