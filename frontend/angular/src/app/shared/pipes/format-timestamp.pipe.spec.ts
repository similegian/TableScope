import { FormatTimestampPipe } from './format-timestamp.pipe';

describe('FormatTimestampPipe', () => {
  const pipe = new FormatTimestampPipe();

  it('shows the date and the time to the second, without the raw format', () => {
    const shown = pipe.transform('2026-12-30T08:30:05.123+10:00');

    expect(shown).toContain('2026');
    expect(shown).toMatch(/30.05/u);
    expect(shown).not.toMatch(/T\d|\.123|\+10/u);
  });

  it('shows the same moment the same way, whatever offset the server uses', () => {
    expect(pipe.transform('2026-12-30T08:30:05+10:00')).toBe(pipe.transform('2026-12-29T22:30:05Z'));
  });

  it.each(['not a date', 'table 1', '2026-99-99T00:00:00Z'])('leaves "%s", which is not a timestamp, unchanged', (value) => {
    expect(pipe.transform(value)).toBe(value);
  });
});
