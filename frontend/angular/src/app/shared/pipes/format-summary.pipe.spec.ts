import { FormatSummaryPipe } from './format-summary.pipe';

describe('FormatSummaryPipe', () => {
  const pipe = new FormatSummaryPipe();

  describe('transform', () => {
    const testCases = [
      { input: 0, expected: '0' },
      { input: 999, expected: '999' },
      { input: 1000, expected: '1,000' },
      { input: 9999, expected: '9,999' },
      { input: 10_000, expected: '10.0K' },
      { input: 10_500, expected: '10.5K' },
      { input: 999_999, expected: '1,000.0K' }, // boundary case
      { input: 1_000_000, expected: '1.0M' },
      { input: 1_500_000, expected: '1.5M' },
      { input: 2_500_000, expected: '2.5M' },
      { input: 1_234_500_000, expected: '1,234.5M' }
    ];

    for (const { input, expected } of testCases) {
      it(`should format ${String(input)} as "${expected}"`, () => {
        expect(pipe.transform(input)).toBe(expected);
      });
    }

    it('should handle negative numbers by formatting the absolute value', () => {
      expect(pipe.transform(-1500)).toBe('1,500');
      expect(pipe.transform(-2_500_000)).toBe('2.5M');
    });
  });
});
