import { Pipe, type PipeTransform } from '@angular/core';

/**
 * Formats table cell numbers according to the spec:
 * - Zero values display as '—' (dash)
 * - Non-zero values display with locale thousands separators
 * - No scale suffixes (full numbers only)
 */
@Pipe({
  name: 'formatTableCell'
})
export class FormatTableCellPipe implements PipeTransform {
  transform(value: number): string {
    return value === 0 ? '—' : new Intl.NumberFormat().format(value);
  }
}
