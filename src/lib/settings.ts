export type Appearance = 'system' | 'light' | 'dark';
export type ResolvedAppearance = 'light' | 'dark';

export interface AppSettings {
  appearance: Appearance;
}

export const APPEARANCES: readonly Appearance[] = ['system', 'light', 'dark'];
export const DEFAULT_APPEARANCE: Appearance = 'system';
export const DEFAULT_SETTINGS: AppSettings = { appearance: DEFAULT_APPEARANCE };
export const OPEN_SETTINGS_EVENT = 'linelet:open-settings';

export function isAppearance(value: unknown): value is Appearance {
  return value === 'system' || value === 'light' || value === 'dark';
}

/** Resolve the appearance preference against the macOS light/dark preference. */
export function resolveAppearance(appearance: Appearance, prefersDark: boolean): ResolvedAppearance {
  if (appearance === 'system') return prefersDark ? 'dark' : 'light';
  return appearance;
}

function isSettingsPayload(value: unknown): value is AppSettings {
  if (typeof value !== 'object' || value === null) return false;
  return isAppearance((value as Record<string, unknown>).appearance);
}

/** Load the persisted settings JSON from the Blood backend at `GET /api/settings`. */
export async function loadSettings(): Promise<AppSettings> {
  const response = await fetch('/api/settings');
  if (!response.ok) {
    throw new Error(`Load settings failed with status ${response.status}`);
  }
  const payload: unknown = await response.json();
  if (!isSettingsPayload(payload)) {
    throw new Error('Load settings response was malformed');
  }
  return { appearance: payload.appearance };
}

/** Persist settings as JSON through the Blood backend at `PUT /api/settings`. */
export async function saveSettings(settings: AppSettings): Promise<void> {
  const response = await fetch('/api/settings', {
    method: 'PUT',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ appearance: settings.appearance }),
  });
  if (!response.ok) {
    throw new Error(`Save settings failed with status ${response.status}`);
  }
}

/** Best-effort save used while the page is being hidden or closed. */
export function sendSettingsBeacon(settings: AppSettings): void {
  if (typeof navigator === 'undefined' || typeof navigator.sendBeacon !== 'function') return;
  const body = new Blob([JSON.stringify({ appearance: settings.appearance })], {
    type: 'application/json',
  });
  navigator.sendBeacon('/api/settings', body);
}

/** Toggle the `.light` class that Tailwind's `light:` variant and color-scheme key off. */
export function applyAppearance(
  resolved: ResolvedAppearance,
  root: Pick<Element, 'classList'> = document.documentElement,
): void {
  root.classList.toggle('light', resolved === 'light');
}
