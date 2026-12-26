import { describe, expect, it } from 'vitest';
import { readTextFile } from './drop';

describe('readTextFile', () => {
  it('reads UTF-8 text and drops the byte order mark', async () => {
    await expect(readTextFile(new File(['\uFEFFcafé\nb'], 'a.txt'))).resolves.toBe('café\nb');
  });

  it('normalizes line endings', async () => {
    await expect(readTextFile(new File(['a\r\nb\rc\n'], 'a.txt'))).resolves.toBe('a\nb\nc\n');
  });

  it.each([
    ['invalid UTF-8', new Uint8Array([0x89, 0x50, 0xff])],
    ['NUL bytes', new Uint8Array([0x61, 0x00])],
    ['oversized', new Uint8Array(8 * 1024 * 1024 + 1)],
  ])('rejects %s', async (_label, bytes) => {
    await expect(readTextFile(new File([bytes], 'a.bin'))).rejects.toThrow();
  });
});
