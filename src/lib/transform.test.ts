import { describe, expect, it } from 'vitest';
import { joinLines, parseLines, SEPARATORS, type Separator } from './transform';

const parseCases: Array<[input: string, expected: string[]]> = [
  ['apple\nbanana\ncherry', ['apple', 'banana', 'cherry']],
  ['  a  \n\n  b\t\n', ['a', 'b']],
  ['   \n\t\n', []],
  ['a\r\nb\r\n', ['a', 'b']],
  ['a|b\nc', ['a|b', 'c']],
  ['a\na\nb', ['a', 'a', 'b']],
  ['', []],
];

describe('parseLines', () => {
  it.each(parseCases)('parses %j', (input, expected) => {
    expect(parseLines(input)).toEqual(expected);
  });

  it('trims only leading and trailing whitespace, keeping inner spaces', () => {
    expect(parseLines('\t  hello world  \n')).toEqual(['hello world']);
  });

  it('ignores whitespace-only lines', () => {
    expect(parseLines('a\n \n\t\n   \nb')).toEqual(['a', 'b']);
  });
});

const joinCases: Array<[lines: string[], separator: Separator, expected: string]> = [
  [['apple', 'banana', 'cherry'], '|', 'apple|banana|cherry'],
  [['apple', 'banana', 'cherry'], ',', 'apple,banana,cherry'],
  [['a', 'b'], '|', 'a|b'],
  [['a', 'b'], ',', 'a,b'],
  [[], '|', ''],
  [[], ',', ''],
];

describe('joinLines', () => {
  it.each(joinCases)('joins %j with %j', (lines, separator, expected) => {
    expect(joinLines(lines, separator)).toBe(expected);
  });

  it('does not escape separators embedded in values', () => {
    expect(joinLines(['a|b', 'c'], '|')).toBe('a|b|c');
    expect(joinLines(['a,b', 'c'], ',')).toBe('a,b,c');
  });
});

const pipelineCases: Array<[input: string, separator: Separator, expected: string]> = [
  ['apple\nbanana\ncherry', '|', 'apple|banana|cherry'],
  ['  a  \n\n  b\t\n', '|', 'a|b'],
  ['   \n\t\n', '|', ''],
  ['a\r\nb\r\n', '|', 'a|b'],
  ['a|b\nc', '|', 'a|b|c'],
  ['a\na\nb', '|', 'a|a|b'],
  ['', '|', ''],
  ['one\ntwo', ',', 'one,two'],
];

describe('parse + join pipeline', () => {
  it.each(pipelineCases)('transforms %j with %j', (input, separator, expected) => {
    expect(joinLines(parseLines(input), separator)).toBe(expected);
  });

  it('exposes only pipe and comma separators', () => {
    expect(SEPARATORS).toEqual(['|', ',']);
  });
});
