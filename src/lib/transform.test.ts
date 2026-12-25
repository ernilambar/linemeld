import { afterEach, describe, expect, it, vi } from 'vitest';
import { SEPARATORS, transformInput } from './transform';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('transformInput', () => {
  it('posts input and separator to the backend and returns the result', async () => {
    const fetchMock = vi.fn(async () =>
      jsonResponse({ lines: ['apple', 'banana'], count: 2, output: 'apple|banana' }),
    );
    vi.stubGlobal('fetch', fetchMock);

    const result = await transformInput('  apple \n\nbanana\n', '|');

    expect(result).toEqual({ lines: ['apple', 'banana'], count: 2, output: 'apple|banana' });
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe('/api/transform');
    expect(init.method).toBe('POST');
    expect(init.headers).toEqual({ 'content-type': 'application/json' });
    expect(init.body).toBe(JSON.stringify({ input: '  apple \n\nbanana\n', separator: '|' }));
  });

  it('forwards the abort signal', async () => {
    const fetchMock = vi.fn(async () => jsonResponse({ lines: [], count: 0, output: '' }));
    vi.stubGlobal('fetch', fetchMock);
    const controller = new AbortController();

    await transformInput('', ',', controller.signal);

    const [, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(init.signal).toBe(controller.signal);
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => jsonResponse({ error: 'bad request' }, 400)),
    );

    await expect(transformInput('a\nb', '|')).rejects.toThrow('status 400');
  });

  it.each([
    ['missing output', { lines: ['a'], count: 1 }],
    ['wrong count', { lines: ['a', 'b'], count: 1, output: 'a' }],
    ['non-string line', { lines: ['a', 2], count: 2, output: 'a' }],
    ['non-integer count', { lines: [], count: 0.5, output: '' }],
    ['non-object', 'not json'],
  ])('throws on malformed response (%s)', async (_label, body) => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => jsonResponse(body)),
    );

    await expect(transformInput('a', '|')).rejects.toThrow('malformed');
  });

  it('exposes only pipe and comma separators', () => {
    expect(SEPARATORS).toEqual(['|', ',']);
  });
});
