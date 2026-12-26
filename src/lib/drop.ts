// Leaves room for JSON escaping under the backend's 16 MiB request limit.
const MAX_FILE_BYTES = 8 * 1024 * 1024;

/** Read a dropped file as UTF-8 text with `\n` line endings. Throws when it is too large or not text. */
export async function readTextFile(file: File): Promise<string> {
  if (file.size > MAX_FILE_BYTES) throw new Error('File is too large');
  const text = new TextDecoder('utf-8', { fatal: true }).decode(await file.arrayBuffer());
  if (text.includes('\0')) throw new Error('File is not text');
  return text.replace(/\r\n?/g, '\n');
}
