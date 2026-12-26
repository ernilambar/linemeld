# AGENTS.md

## Overview

Linemeld converts between newline lists and delimited lines. It is a native macOS app for Apple Silicon (macOS 15+): a Svelte 5 SPA frontend served by a Blood backend that also opens a native WKWebView window. All processing stays local; the backend binds `127.0.0.1` only, using an OS-assigned free port by default.

## Setup

Requires macOS 15+ on Apple Silicon, Xcode Command Line Tools 16.3+, Node.js 20.19+ (or 22.12+ / 24+), pnpm 12+, and the Blood toolchain (`$HOME/.blood/bin/blood`).

```sh
pnpm install
```

## Commands

All frontend commands run from the repository root; backend commands run from `backend/`.

```sh
pnpm dev       # Vite dev server at http://localhost:5173 (proxies /api to the running backend)
pnpm backend   # build dist/ and run the Blood backend on a free loopback port (--no-window)
pnpm test      # Vitest frontend tests
pnpm check     # svelte-check typecheck (Svelte + TypeScript)
pnpm build     # production frontend build to dist/
pnpm app:build # package release/Linemeld.app and release/Linemeld-macos-arm64.zip
pnpm app:dev   # build, install to /Applications/Linemeld.app, and open it
(cd backend && blood check)   # Blood type-check
(cd backend && blood test)    # Blood transform tests
```

The clipboard API requires a secure context (`http://127.0.0.1` or HTTPS).

## Conventions

- Parsing/joining lives in `backend/transform.blood` (`parse_lines`, `dedupe_lines`, `sort_lines`, `quote_line`, `join_lines`, `transform`): pure Blood, no HTTP or native code. Update `backend/transform_tests.blood` whenever transform behavior changes.
- `src/lib/transform.ts` is a thin API client for `POST /api/transform`; its tests mock `fetch`. Never duplicate parse/join logic in the frontend.
- Input persistence lives in `backend/input_store.blood` (`load_input`, `save_input`, atomic writes) and `src/lib/persistence.ts` (`loadInput`, `saveInput`, `sendInputBeacon`). Default store: `~/Library/Application Support/Linemeld/input.txt`; `APP_DATA_DIR` overrides it.
- `settings.json` holds only what the Settings window shows (`appearance`; `backend/settings_store.blood`, `src/lib/settings.ts`). Everything else the UI remembers (join options, divider position) goes in `state.json` (`backend/state_store.blood`, `src/lib/state.ts`).
- Port selection lives in `backend/main.blood`: the backend binds a free loopback port by default (`--port` or `APP_PORT` fixes it). `pnpm backend` sets `APP_PORT_FILE=.backend-port` for the Vite dev proxy, which reads and watches that file in `vite.config.ts`.
- Window frame and maximized-state persistence lives in `backend/window_state.blood` (`load_window_state`, `save_window_state`), stored as `window.json` in the same data directory and applied/captured by the native shell.
- HTTP routing and static hosting live in `backend/app.blood` (`ApiApp`: `/api/transform`, `/api/health`, `/api/input`, `/api/settings`, `/api/state`, SPA fallback to `index.html`). Entry/wiring lives in `backend/main.blood`.
- Native window FFI lives in `backend/native.blood` and `backend/native/webview_mac.m` (Objective-C WKWebView host), with the C ABI in `backend/native/shell_native.h`. The page owns settings and state. Native menus and the native Settings window dispatch `window` events to it (`copy-result`, `clear-input`, `set-appearance`); it posts back to the `appearance` message handler (themes and first reveals the window) and `menuState` (enables menu items). The page side lives in `src/lib/settings.ts` (`syncWindowAppearance`, `syncMenuState`).
- Use Svelte 5 runes only (`$state`, `$derived`, `$effect`). No Svelte stores or legacy `$:` reactivity; UI and interaction logic live in `src/App.svelte`.
- Tailwind CSS v4 via `@tailwindcss/vite`, imported in `src/app.css` with `@import "tailwindcss";`. There is no `tailwind.config.js`. Colors are CSS variables in `src/app.css` (dark by default, `.light` overrides). Buttons, selects, and inputs undo the Tailwind reset so WebKit draws standard macOS controls; do not restyle them, except the accent-colored Copy button (`.primary`).
- Joining does not escape separator characters inside values — do not add escaping unless requirements change.
- Desktop target is macOS 15+ on Apple Silicon (arm64) only. Build outputs go to `release/` (gitignored).
- App icon masters are `assets/icon.svg` and `assets/icon-small.svg` (frameless, 16 and 32 px); `scripts/make-icon.sh` regenerates `assets/icon.icns`, `assets/icon.png`, and `assets/icon-128.png` (needs macOS `sips`/`iconutil`). `build-app.sh` bundles `icon.icns` and sets `CFBundleIconFile`.
- Avoid mentioning the app name in code, UI strings, and comments whenever possible. Where it is required, use the existing single source (`APP_NAME` in `src/lib/about.ts`, `TITLE` in `backend/main.blood`) instead of hardcoding it, so a future rename stays maintainable.

## Changelog

`CHANGELOG.md` is managed with `npx --yes @nilambar/flatlog@3.2.0` (`next`, `bullet "Added: Thing"`, `release X.Y.Z`, `validate X.Y.Z`). `release.yml` uses the tagged version's entry as the release body. Entries are flat bullets prefixed `Added:`, `Changed:`, or `Fixed:`, in that order.

## Releasing

`package.json` is the only app version to bump. `build-app.sh` stamps it into `CFBundleShortVersionString`, so leave `packaging/macos/Info.plist`, `backend/package.blood`, and `backend/package.lock` alone.

1. Set `version` in `package.json` to `X.Y.Z`.
2. Run `npx --yes @nilambar/flatlog@3.2.0 release X.Y.Z` to date the unreleased changelog block, then `validate X.Y.Z`. If there is no unreleased block, run `next` and add bullets first.
3. Run `sh scripts/check-version.sh vX.Y.Z`, the quality gate, and `pnpm app:build`.

A `vX.Y.Z` tag triggers `release.yml`, which checks the tag against `package.json`, builds the app, and publishes the GitHub release.

## Quality gate

Before declaring a task complete, run this exact sequence from the repository root and require exit code 0 from every command:

```sh
pnpm test
pnpm check
pnpm build
(cd backend && blood check && blood test)
```

For packaging, native-shell, or manifest changes, also run `pnpm app:build`.
