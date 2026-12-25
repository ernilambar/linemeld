import { describe, expect, it } from 'vitest';
import packageJson from '../../package.json';
import {
  APP_DESCRIPTION,
  APP_NAME,
  APP_PLATFORM,
  APP_REPOSITORY_URL,
  APP_STACK,
  APP_TAGLINE,
  APP_VERSION,
} from './about';

describe('about metadata', () => {
  it('uses the package.json version', () => {
    expect(APP_VERSION).toBe(packageJson.version);
  });

  it('describes the app', () => {
    expect(APP_NAME).toBe('Linelet');
    expect(APP_TAGLINE).toBe('Newline list to single-line delimited string');
    expect(APP_DESCRIPTION).toContain('newline-separated list');
    expect(APP_PLATFORM).toBe('macOS 15+ · Apple Silicon');
    expect(APP_STACK).toContain('Svelte 5');
    expect(APP_REPOSITORY_URL).toBe('https://github.com/ernilambar/linelet');
  });
});
