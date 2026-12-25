import { afterEach, describe, expect, it, vi } from 'vitest';
import { loadInput, saveInput, sendInputBeacon } from './persistence';

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('loadInput', () => {
  it('gets saved input from the backend', async () => {
    const fetchMock = vi.fn(async () => jsonResponse({ input: 'one\ntwo' }));
    vi.stubGlobal('fetch', fetchMock);

    await expect(loadInput()).resolves.toBe('one\ntwo');
    expect(fetchMock).toHaveBeenCalledWith('/api/input');
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(loadInput()).rejects.toThrow('status 500');
  });

  it.each([{}, { input: 1 }, null, 'text'])('throws on malformed response %j', async (body) => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse(body)));

    await expect(loadInput()).rejects.toThrow('malformed');
  });
});

describe('saveInput', () => {
  it('sends input JSON to the backend', async () => {
    const fetchMock = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal('fetch', fetchMock);

    await saveInput('one\ntwo');

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe('/api/input');
    expect(init.method).toBe('PUT');
    expect(init.headers).toEqual({ 'content-type': 'application/json' });
    expect(init.body).toBe(JSON.stringify({ input: 'one\ntwo' }));
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(saveInput('x')).rejects.toThrow('status 500');
  });
});

describe('sendInputBeacon', () => {
  it('sends input as a JSON blob', async () => {
    const sendBeacon = vi.fn(() => true);
    vi.stubGlobal('navigator', { sendBeacon });

    sendInputBeacon('a\nb');

    expect(sendBeacon).toHaveBeenCalledTimes(1);
    const [url, body] = sendBeacon.mock.calls[0] as unknown as [string, Blob];
    expect(url).toBe('/api/input');
    expect(await body.text()).toBe(JSON.stringify({ input: 'a\nb' }));
  });
});
