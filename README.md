# Linelet

A fast, keyboard-first, client-side web utility that converts a newline-separated list into a single-line string delimited by `|` or `,`. Everything runs locally in the browser; there is no backend.

## Behavior

- Paste or type one value per line into the input box. The output preview updates live.
- Each line is trimmed (leading/trailing whitespace removed); empty and whitespace-only lines are ignored; order and duplicates are preserved.
- Handles both Unix (`\n`) and Windows (`\r\n`) line endings.
- Toggle the separator between **Pipe `|`** (default) and **Comma `,`**.
- The badge shows the count of valid (non-empty) lines.
- **Copy** copies the output to the clipboard (disabled when the output is empty) and shows "Copied!" for 2 seconds. A failed clipboard write shows "Copy failed".
- `Cmd + Enter` (macOS) or `Ctrl + Enter` (Windows/Linux) copies the output from anywhere on the page. With empty output it does nothing (and never inserts a newline).
- **Clear** empties the input and output and refocuses the input. The selected separator is kept.

Values are joined as-is: separator characters inside a line are not escaped or quoted.

The clipboard API requires a secure context — `http://localhost` or HTTPS.

## Development

Requires Node.js 20.19+ (or 22.12+ / 24+) and pnpm 12+.

```sh
pnpm install   # install dependencies
pnpm dev       # start dev server
pnpm test      # run transform unit tests (Vitest)
pnpm check     # type-check Svelte + TypeScript (svelte-check)
pnpm build     # production build to dist/
pnpm preview   # serve the production build locally
```

## Deployment

The build output in `dist/` is fully static — host it on any static file host (GitHub Pages, Netlify, Cloudflare Pages, S3, …).

The app is assumed to be served from the domain root. To serve it under a subpath (e.g. `https://example.com/linelet/`), set `base: './'` in `vite.config.ts` and rebuild.

## Stack

Svelte 5 (runes) · Vite · TypeScript · Tailwind CSS v4 · Vitest
