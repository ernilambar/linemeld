import { describe, expect, it } from 'vitest';
import { APP_NAME, APP_TAGLINE } from './about';

describe('app metadata', () => {
  it('describes the app', () => {
    expect(APP_NAME).toBe('Linelet');
    expect(APP_TAGLINE).toBe('Convert newline lists to a single delimited line');
  });
});
