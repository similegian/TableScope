import { FormatTableCellPipe } from './format-table-cell.pipe';

describe('FormatTableCellPipe', () => {
  const pipe = new FormatTableCellPipe();

  describe('transform', () => {
    it('should display zero values as dash', () => {
      expect(pipe.transform(0)).toBe('—');
    });

    it('should format small numbers with locale formatting', () => {
      expect(pipe.transform(999)).toBe('999');
      expect(pipe.transform(1000)).toBe('1,000');
      expect(pipe.transform(1234)).toBe('1,234');
    });

    it('should format large numbers with locale formatting', () => {
      expect(pipe.transform(10_000)).toBe('10,000');
      expect(pipe.transform(999_999)).toBe('999,999');
      expect(pipe.transform(1_000_000)).toBe('1,000,000');
    });

    it('should handle negative numbers by formatting them', () => {
      expect(pipe.transform(-1234)).toBe('-1,234');
    });
  });
});
