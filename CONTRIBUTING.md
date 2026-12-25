# Contributing to Linelet

Thanks for improving Linelet. It is a small, client-side SPA with no backend; all processing happens in the browser.

## Prerequisites

- Node.js 20.19+ (or 22.12+ / 24+)
- pnpm 12+ (the repository uses `pnpm-lock.yaml`; do not commit npm or yarn lockfiles)

## Setup

```sh
pnpm install
pnpm dev
```

The dev server runs at `http://localhost:5173`.

## Scripts

| Command | Purpose |
| --- | --- |
| `pnpm dev` | Start the Vite dev server |
| `pnpm test` | Run the Vitest unit tests |
| `pnpm check` | Type-check Svelte and TypeScript (`svelte-check`) |
| `pnpm build` | Production build to `dist/` |
| `pnpm preview` | Serve the production build locally |

No linter or formatter is configured. Match the existing style: 2-space indentation, single quotes, semicolons, and Tailwind utility classes.

## Making changes

- Parsing/joining behavior lives in `src/lib/transform.ts`. Keep it pure (no DOM or Svelte imports) and update `src/lib/transform.test.ts` when behavior changes.
- UI, state, and interactions live in `src/App.svelte` and use Svelte 5 runes (`$state`, `$derived`, `$effect`).
- If you change user-visible behavior, update `README.md` to match.

## Before opening a pull request

Run the full quality gate locally and make sure every command exits 0:

```sh
pnpm test
pnpm check
pnpm build
```

Describe the behavior change and how you verified it. Keep pull requests focused.
