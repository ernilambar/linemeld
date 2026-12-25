export type Separator = '|' | ',';

export const SEPARATORS: readonly Separator[] = ['|', ','];

/** Response returned by the Blood backend at `POST /api/transform`. */
export interface TransformResult {
  lines: string[];
  count: number;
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
    typeof record.output === 'string'
  );
}

/**
 * Ask the Blood backend to split `input` into trimmed, non-empty lines and join them
 * with `separator`. Abortable through `signal`.
 */
export async function transformInput(
  input: string,
  separator: Separator,
  signal?: AbortSignal,
): Promise<TransformResult> {
  const response = await fetch('/api/transform', {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ input, separator }),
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
