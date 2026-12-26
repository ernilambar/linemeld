export type Quote = 'none' | 'single' | 'double';
export type Sort = 'none' | 'asc' | 'desc' | 'reverse';

export interface TransformOptions {
  /** Splits items within a line; line breaks always split too. */
  delimiter: string;
  separator: string;
  quote: Quote;
  dedupe: boolean;
  sort: Sort;
}

/** Presets for both splitting and joining; any other string is also accepted. */
export const SEPARATORS: readonly { value: string; label: string }[] = [
  { value: '|', label: 'Pipe |' },
  { value: ',', label: 'Comma ,' },
  { value: ', ', label: 'Comma + space' },
  { value: ';', label: 'Semicolon ;' },
  { value: ' ', label: 'Space' },
  { value: '\t', label: 'Tab' },
  { value: '\n', label: 'New line' },
];

export const QUOTES: readonly { value: Quote; label: string }[] = [
  { value: 'none', label: 'None' },
  { value: 'single', label: "Single '" },
  { value: 'double', label: 'Double "' },
];

export const SORTS: readonly { value: Sort; label: string }[] = [
  { value: 'none', label: 'Original' },
  { value: 'asc', label: 'A → Z' },
  { value: 'desc', label: 'Z → A' },
  { value: 'reverse', label: 'Reversed' },
];

export function isQuote(value: unknown): value is Quote {
  return QUOTES.some((quote) => quote.value === value);
}

export function isSort(value: unknown): value is Sort {
  return SORTS.some((sort) => sort.value === value);
}

export function isPresetSeparator(separator: string): boolean {
  return SEPARATORS.some((preset) => preset.value === separator);
}

/** Response returned by the Blood backend at `POST /api/transform`. */
export interface TransformResult {
  lines: string[];
  count: number;
  /** Number of repeated lines dropped; 0 when deduplication is off. */
  removed: number;
  output: string;
}

function isTransformResult(value: unknown): value is TransformResult {
  if (typeof value !== 'object' || value === null) return false;
  const record = value as Record<string, unknown>;
  return (
    Array.isArray(record.lines) &&
    record.lines.every((line) => typeof line === 'string') &&
    typeof record.count === 'number' &&
    Number.isInteger(record.count) &&
    record.count === record.lines.length &&
    typeof record.removed === 'number' &&
    Number.isInteger(record.removed) &&
    typeof record.output === 'string'
  );
}

/**
 * Ask the Blood backend to split `input` into trimmed, non-empty items and join them
 * using `options`. Abortable through `signal`.
 */
export async function transformInput(
  input: string,
  { delimiter, separator, quote, dedupe, sort }: TransformOptions,
  signal?: AbortSignal,
): Promise<TransformResult> {
  const response = await fetch('/api/transform', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ input, delimiter, separator, quote, dedupe, sort }),
    signal,
  });
  if (!response.ok) {
    throw new Error(`Transform request failed with status ${response.status}`);
  }
  const payload: unknown = await response.json();
  if (!isTransformResult(payload)) {
    throw new Error('Transform response was malformed');
  }
  return payload;
}
