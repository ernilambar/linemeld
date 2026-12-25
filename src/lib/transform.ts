export type Separator = '|' | ',';

export const SEPARATORS: readonly Separator[] = ['|', ','];

/**
 * Split input into trimmed, non-empty lines, preserving order.
 * Handles Unix (\n) and Windows (\r\n) line endings.
 */
export function parseLines(input: string): string[] {
  return input
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter((line) => line.length > 0);
}

/** Join parsed lines with the selected separator, without escaping. */
export function joinLines(lines: string[], separator: Separator): string {
  return lines.join(separator);
}
