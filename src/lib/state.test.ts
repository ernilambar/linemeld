import { afterEach, describe, expect, it, vi } from 'vitest';
import { loadState, saveState, sendStateBeacon, type AppState } from './state';

const SAVED: AppState = {
  mode: 'split',
  separator: ', ',
  quote: 'single',
  dedupe: true,
  sort: 'asc',
  split: 40,
};

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('loadState', () => {
  it('gets persisted state from the backend', async () => {
    const fetchMock = vi.fn(async () => jsonResponse(SAVED));
    vi.stubGlobal('fetch', fetchMock);

    await expect(loadState()).resolves.toEqual(SAVED);
    expect(fetchMock).toHaveBeenCalledWith('/api/state');
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(loadState()).rejects.toThrow('status 500');
  });

  it.each([
    ['invalid mode', { ...SAVED, mode: 'merge' }],
    ['non-string separator', { ...SAVED, separator: 1 }],
    ['invalid quote', { ...SAVED, quote: 'backtick' }],
    ['non-boolean dedupe', { ...SAVED, dedupe: 'yes' }],
    ['invalid sort', { ...SAVED, sort: 'random' }],
    ['non-number split', { ...SAVED, split: '40' }],
    ['null', null],
  ])('throws on malformed response (%s)', async (_label, body) => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse(body)));

    await expect(loadState()).rejects.toThrow('malformed');
  });
});

describe('saveState', () => {
  it('puts state JSON to the backend', async () => {
    const fetchMock = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal('fetch', fetchMock);

    await saveState(SAVED);

    expect(fetchMock).toHaveBeenCalledWith('/api/state', {
      method: 'PUT',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(SAVED),
    });
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(saveState(SAVED)).rejects.toThrow('status 500');
  });
});

describe('sendStateBeacon', () => {
  it('sends state as a JSON blob', async () => {
    const sendBeacon = vi.fn(() => true);
    vi.stubGlobal('navigator', { sendBeacon });

    sendStateBeacon(SAVED);

    const [url, body] = sendBeacon.mock.calls[0] as unknown as [string, Blob];
    expect(url).toBe('/api/state');
    expect(await body.text()).toBe(JSON.stringify(SAVED));
  });
});
