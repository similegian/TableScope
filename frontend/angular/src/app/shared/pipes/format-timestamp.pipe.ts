import { Pipe, type PipeTransform } from '@angular/core';

// Browsers also read other text as a date, for example 'table 1'
const ISO_TIMESTAMP = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/u;

/**
 * Shows a timestamp from the server in the user's locale and time zone.
 * One that cannot be read is shown unchanged.
 */
@Pipe({
  name: 'formatTimestamp'
})
export class FormatTimestampPipe implements PipeTransform {
  transform(value: string): string {
    const date = new Date(value);
    return !ISO_TIMESTAMP.test(value) || Number.isNaN(date.getTime())
      ? value
      : new Intl.DateTimeFormat(undefined, { dateStyle: 'medium', timeStyle: 'medium' }).format(date);
  }
}
