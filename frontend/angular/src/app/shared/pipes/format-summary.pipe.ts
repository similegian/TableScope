import { Pipe, type PipeTransform } from '@angular/core';

/**
 * Formats summary total numbers with scale suffixes according to the spec:
 * - 0 – 9,999: Full integer with thousands separator (e.g., "1,234")
 * - 10,000 – 999,999: Rounded to 1 decimal place with K suffix (e.g., "10.5K")
 * - 1,000,000+: Rounded to 1 decimal place with M suffix (e.g., "2.3M")
 */
@Pipe({
  name: 'formatSummary'
})
export class FormatSummaryPipe implements PipeTransform {
  transform(value: number): string {
    const absValue = Math.abs(value);
    
    if (absValue < 10_000) {
      return new Intl.NumberFormat().format(absValue);
    }

    const oneDecimal = new Intl.NumberFormat(undefined, { minimumFractionDigits: 1, maximumFractionDigits: 1 });
    return absValue < 1_000_000 ? `${oneDecimal.format(absValue / 1000)}K` : `${oneDecimal.format(absValue / 1_000_000)}M`;
  }
}
