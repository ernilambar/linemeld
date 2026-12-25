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
pnpm install
pnpm build
pnpm backend   # Blood backend on http://127.0.0.1:8080 (HTTP only)
pnpm dev       # Vite dev server at http://localhost:5173, proxies /api to :8080
```

Set `LINELET_PORT` in both terminals to use another backend port.

## Scripts

| Command | Purpose |
| --- | --- |
| `pnpm dev` | Start the Vite dev server (proxies `/api` to the backend) |
| `pnpm backend` | Build the frontend and run the Blood backend without a window |
| `pnpm test` | Run the Vitest frontend tests |
| `pnpm check` | Type-check Svelte and TypeScript (`svelte-check`) |
| `pnpm build` | Production frontend build to `dist/` |
| `pnpm app:build` | Package `release/Linelet.app` and `release/Linelet-macos-arm64.zip` |
| `(cd backend && blood check)` | Type-check the Blood backend |
| `(cd backend && blood test)` | Run the Blood transform tests |

No linter or formatter is configured. Match the existing style: 2-space indentation, single quotes, semicolons, and Tailwind utility classes.

## Making changes

- Parsing/joining behavior lives in `backend/transform.blood`. Keep it pure (no HTTP, filesystem, or native calls) and update `backend/transform_tests.blood` when behavior changes.
- `src/lib/transform.ts` is only an API client for `POST /api/transform`; update `src/lib/transform.test.ts` when its request/response contract changes.
- HTTP routes and static serving live in `backend/app.blood`; startup and window wiring live in `backend/main.blood`.
- Native window code lives in `backend/native/webview_mac.m` (Objective-C) against `backend/native/linelet_native.h`.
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
