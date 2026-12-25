export async function loadInput(): Promise<string> {
  const response = await fetch('/api/input');
  if (!response.ok) {
    throw new Error(`Load input failed with status ${response.status}`);
  }
  const payload: unknown = await response.json();
  if (typeof payload !== 'object' || payload === null) {
    throw new Error('Load input response was malformed');
  }
  const input = (payload as Record<string, unknown>).input;
  if (typeof input !== 'string') {
    throw new Error('Load input response was malformed');
  }
  return input;
}

export async function saveInput(input: string): Promise<void> {
  const response = await fetch('/api/input', {
    method: 'PUT',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ input }),
  });
  if (!response.ok) {
    throw new Error(`Save input failed with status ${response.status}`);
  }
}

export function sendInputBeacon(input: string): void {
  if (typeof navigator === 'undefined' || typeof navigator.sendBeacon !== 'function') return;
  const body = new Blob([JSON.stringify({ input })], { type: 'application/json' });
  navigator.sendBeacon('/api/input', body);
}
