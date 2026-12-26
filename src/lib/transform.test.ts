import { afterEach, describe, expect, it, vi } from 'vitest';
import { isPresetSeparator, isQuote, isSort, transformInput, type TransformOptions } from './transform';

const OPTIONS: TransformOptions = { delimiter: '\n', separator: '|', quote: 'none', dedupe: false, sort: 'none' };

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
  it('posts input and options to the backend and returns the result', async () => {
    const fetchMock = vi.fn(async () =>
      jsonResponse({ lines: ['apple', 'banana'], count: 2, removed: 0, output: 'apple|banana' }),
    );
    vi.stubGlobal('fetch', fetchMock);

    const result = await transformInput('  apple \n\nbanana\n', {
      delimiter: '|',
      separator: ', ',
      quote: 'single',
      dedupe: true,
      sort: 'asc',
    });

    expect(result).toEqual({ lines: ['apple', 'banana'], count: 2, removed: 0, output: 'apple|banana' });
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe('/api/transform');
    expect(init.method).toBe('POST');
    expect(init.headers).toEqual({ 'content-type': 'application/json' });
    expect(init.body).toBe(
      JSON.stringify({
        input: '  apple \n\nbanana\n',
        delimiter: '|',
        separator: ', ',
        quote: 'single',
        dedupe: true,
        sort: 'asc',
      }),
    );
  });

  it('forwards the abort signal', async () => {
    const fetchMock = vi.fn(async () => jsonResponse({ lines: [], count: 0, removed: 0, output: '' }));
    vi.stubGlobal('fetch', fetchMock);
    const controller = new AbortController();

    await transformInput('', OPTIONS, controller.signal);

    const [, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(init.signal).toBe(controller.signal);
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => jsonResponse({ error: 'bad request' }, 400)),
    );

    await expect(transformInput('a\nb', OPTIONS)).rejects.toThrow('status 400');
  });

  it.each([
    ['missing output', { lines: ['a'], count: 1, removed: 0 }],
    ['wrong count', { lines: ['a', 'b'], count: 1, removed: 0, output: 'a' }],
    ['non-string line', { lines: ['a', 2], count: 2, removed: 0, output: 'a' }],
    ['non-integer count', { lines: [], count: 0.5, removed: 0, output: '' }],
    ['missing removed', { lines: ['a'], count: 1, output: 'a' }],
    ['non-object', 'not json'],
  ])('throws on malformed response (%s)', async (_label, body) => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => jsonResponse(body)),
    );

    await expect(transformInput('a', OPTIONS)).rejects.toThrow('malformed');
  });
});

describe('options', () => {
  it('distinguishes preset separators from custom ones', () => {
    expect(isPresetSeparator('|')).toBe(true);
    expect(isPresetSeparator(', ')).toBe(true);
    expect(isPresetSeparator('\t')).toBe(true);
    expect(isPresetSeparator('\n')).toBe(true);
    expect(isPresetSeparator(' OR ')).toBe(false);
    expect(isPresetSeparator('')).toBe(false);
  });

  it('validates quote styles', () => {
    expect(isQuote('none')).toBe(true);
    expect(isQuote('single')).toBe(true);
    expect(isQuote('double')).toBe(true);
    expect(isQuote('backtick')).toBe(false);
  });

  it('validates sort orders', () => {
    expect(isSort('none')).toBe(true);
    expect(isSort('asc')).toBe(true);
    expect(isSort('desc')).toBe(true);
    expect(isSort('reverse')).toBe(true);
    expect(isSort('random')).toBe(false);
  });
});
