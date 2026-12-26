import { isQuote, isSort, type TransformOptions } from './transform';

/** UI state restored on the next launch. User preferences belong in `AppSettings`. */
export interface AppState extends TransformOptions {
  /** Height share of the input pane, in percent. */
  split: number;
}

// The backend rejects split values outside this range.
export const MIN_SPLIT = 20;
export const MAX_SPLIT = 80;
export const DEFAULT_STATE: AppState = {
  separator: '|',
  quote: 'none',
  dedupe: true,
  sort: 'none',
  split: 50,
};

function isStatePayload(value: unknown): value is AppState {
  if (typeof value !== 'object' || value === null) return false;
  const record = value as Record<string, unknown>;
  return (
    typeof record.separator === 'string' &&
    isQuote(record.quote) &&
    typeof record.dedupe === 'boolean' &&
    isSort(record.sort) &&
    typeof record.split === 'number'
  );
}

/** Load the persisted state JSON from the Blood backend at `GET /api/state`. */
export async function loadState(): Promise<AppState> {
  const response = await fetch('/api/state');
  if (!response.ok) {
    throw new Error(`Load state failed with status ${response.status}`);
  }
  const payload: unknown = await response.json();
  if (!isStatePayload(payload)) {
    throw new Error('Load state response was malformed');
  }
  return payload;
}

/** Persist state as JSON through the Blood backend at `PUT /api/state`. */
export async function saveState(state: AppState): Promise<void> {
  const response = await fetch('/api/state', {
    method: 'PUT',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify(state),
  });
  if (!response.ok) {
    throw new Error(`Save state failed with status ${response.status}`);
  }
}

/** Best-effort save used while the page is being hidden or closed. */
export function sendStateBeacon(state: AppState): void {
  if (typeof navigator === 'undefined' || typeof navigator.sendBeacon !== 'function') return;
  const body = new Blob([JSON.stringify(state)], {
    type: 'application/json',
  });
  navigator.sendBeacon('/api/state', body);
}
