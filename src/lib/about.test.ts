import { describe, expect, it } from 'vitest';
import { APP_TAGLINE } from './about';

describe('app metadata', () => {
  it('describes the app', () => {
    expect(APP_TAGLINE).toBe('Convert between newline lists and delimited lines');
  });
});
