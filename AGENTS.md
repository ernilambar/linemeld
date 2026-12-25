# AGENTS.md

## Overview

Linelet is a client-side SPA that converts newline-separated lists into a single-line string delimited by `|` or `,`. Stack: Svelte 5 (runes), Vite, TypeScript (strict), Tailwind CSS v4, Vitest. No backend; all processing stays in the browser.

## Setup

Requires Node.js 20.19+ (or 22.12+ / 24+) and pnpm 12+. No environment variables or other configuration are needed.

```sh
pnpm install
```

## Commands

All commands run from the repository root.

```sh
pnpm dev      # start Vite dev server (http://localhost:5173)
pnpm build    # production build to dist/
pnpm test     # Vitest unit tests
pnpm check    # svelte-check typecheck (Svelte + TypeScript)
pnpm preview  # serve the production build locally
```

Lint and format are not configured in this repository: `pnpm check` is the static check, and formatting follows the existing style (2-space indent, single quotes, semicolons).

The clipboard API requires a secure context (`http://localhost` or HTTPS).

## Conventions

- Keep parsing/joining pure in `src/lib/transform.ts` (`parseLines`, `joinLines`, `Separator`): no DOM, Svelte, or state code there. Update `src/lib/transform.test.ts` whenever transform behavior changes.
- Use Svelte 5 runes only (`$state`, `$derived`, `$effect`). No Svelte stores or legacy `$:` reactivity; UI and interaction logic live in `src/App.svelte`.
- Single source of truth: derive `lines` from `input` once, then derive both the line count and `output` from it. Never parse the input twice.
- Tailwind CSS v4 via `@tailwindcss/vite`, imported in `src/app.css` with `@import "tailwindcss";`. There is no `tailwind.config.js`; the UI is dark-first (`color-scheme: dark`, zinc palette).
- Client-only static SPA: no runtime dependencies beyond bundled Svelte, no backend calls, no network requests. Joining does not escape separator characters inside values — do not add escaping unless requirements change.

## Quality gate

Before declaring a task complete, run this exact sequence from the repository root and require exit code 0 from every command:

```sh
pnpm test
pnpm check
pnpm build
```
