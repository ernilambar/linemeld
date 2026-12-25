import { afterEach, describe, expect, it, vi } from 'vitest';
import {
  DEFAULT_APPEARANCE,
  DEFAULT_SETTINGS,
  applyAppearance,
  isAppearance,
  loadSettings,
  resolveAppearance,
  saveSettings,
  sendSettingsBeacon,
  syncMenuState,
  syncWindowAppearance,
  type AppSettings,
} from './settings';

const SAVED: AppSettings = { appearance: 'dark' };

function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });
}

afterEach(() => {
  vi.unstubAllGlobals();
});

describe('appearance options', () => {
  it('defaults to the system appearance', () => {
    expect(DEFAULT_APPEARANCE).toBe('system');
    expect(DEFAULT_SETTINGS).toEqual({ appearance: 'system' });
  });

  it('validates appearance values', () => {
    expect(isAppearance('system')).toBe(true);
    expect(isAppearance('light')).toBe(true);
    expect(isAppearance('dark')).toBe(true);
    expect(isAppearance('sepia')).toBe(false);
    expect(isAppearance(null)).toBe(false);
  });
});

describe('resolveAppearance', () => {
  it('follows the system preference for system', () => {
    expect(resolveAppearance('system', true)).toBe('dark');
    expect(resolveAppearance('system', false)).toBe('light');
  });

  it('honors explicit light and dark overrides', () => {
    expect(resolveAppearance('light', true)).toBe('light');
    expect(resolveAppearance('dark', false)).toBe('dark');
  });
});

describe('loadSettings', () => {
  it('gets persisted settings from the backend', async () => {
    const fetchMock = vi.fn(async () => jsonResponse(SAVED));
    vi.stubGlobal('fetch', fetchMock);

    await expect(loadSettings()).resolves.toEqual(SAVED);
    expect(fetchMock).toHaveBeenCalledWith('/api/settings');
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(loadSettings()).rejects.toThrow('status 500');
  });

  it.each([
    ['missing appearance', { ...SAVED, appearance: undefined }],
    ['invalid appearance', { ...SAVED, appearance: 'sepia' }],
    ['non-string appearance', { ...SAVED, appearance: 1 }],
    ['non-object', 'dark'],
    ['null', null],
  ])('throws on malformed response (%s)', async (_label, body) => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse(body)));

    await expect(loadSettings()).rejects.toThrow('malformed');
  });
});

describe('saveSettings', () => {
  it('puts settings JSON to the backend', async () => {
    const fetchMock = vi.fn(async () => new Response(null, { status: 204 }));
    vi.stubGlobal('fetch', fetchMock);

    await saveSettings(SAVED);

    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [url, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe('/api/settings');
    expect(init.method).toBe('PUT');
    expect(init.headers).toEqual({ 'content-type': 'application/json' });
    expect(init.body).toBe(JSON.stringify(SAVED));
  });

  it('throws when the backend rejects the request', async () => {
    vi.stubGlobal('fetch', vi.fn(async () => jsonResponse({ error: 'bad' }, 500)));

    await expect(saveSettings(SAVED)).rejects.toThrow('status 500');
  });
});

describe('sendSettingsBeacon', () => {
  it('sends settings as a JSON blob', async () => {
    const sendBeacon = vi.fn(() => true);
    vi.stubGlobal('navigator', { sendBeacon });

    sendSettingsBeacon(SAVED);

    expect(sendBeacon).toHaveBeenCalledTimes(1);
    const [url, body] = sendBeacon.mock.calls[0] as unknown as [string, Blob];
    expect(url).toBe('/api/settings');
    expect(await body.text()).toBe(JSON.stringify(SAVED));
  });
});

describe('applyAppearance', () => {
  it('toggles the light class on the root element', () => {
    const toggle = vi.fn();
    applyAppearance('light', { classList: { toggle } } as unknown as Element);
    expect(toggle).toHaveBeenCalledWith('light', true);

    toggle.mockClear();
    applyAppearance('dark', { classList: { toggle } } as unknown as Element);
    expect(toggle).toHaveBeenCalledWith('light', false);
  });
});

describe('syncWindowAppearance', () => {
  it('posts the preference to the native window', () => {
    const postMessage = vi.fn();
    syncWindowAppearance('dark', { webkit: { messageHandlers: { appearance: { postMessage } } } });
    expect(postMessage).toHaveBeenCalledWith('dark');
  });

  it('does nothing outside the native window', () => {
    expect(() => syncWindowAppearance('dark', {})).not.toThrow();
  });
});

describe('syncMenuState', () => {
  it('posts the menu state to the native window', () => {
    const postMessage = vi.fn();
    const state = { canCopy: true, canClear: false };
    syncMenuState(state, { webkit: { messageHandlers: { menuState: { postMessage } } } });
    expect(postMessage).toHaveBeenCalledWith(state);
  });

  it('does nothing outside the native window', () => {
    expect(() => syncMenuState({ canCopy: false, canClear: false }, {})).not.toThrow();
  });
});
