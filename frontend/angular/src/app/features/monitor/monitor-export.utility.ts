import type { ComparisonWindow } from '../../core/stats.service';
import type { ThresholdSeverity } from '../../core/threshold-store.service';
import type { DisplayRow } from './monitor-table.types';

function getThresholdStatus(rowSeverity: ThresholdSeverity | null): 'none' | 'warning' | 'critical' {
  return rowSeverity ?? 'none';
}

function escapeCsvValue(value: string | number): string {
  // A spreadsheet would run text that starts with one of these as a formula. The apostrophe makes it plain text
  const normalizedValue = typeof value === 'string' && /^[=+\-@\t\r]/u.test(value) ? `'${value}` : String(value);
  return /[",\r\n]/u.test(normalizedValue) ? `"${normalizedValue.replaceAll('"', '""')}"` : normalizedValue;
}

function sanitizeFilenameSegment(value: string): string {
  return value
    .trim()
    .toLowerCase()
    .replaceAll(/[^a-z0-9]+/gu, '-')
    .replaceAll(/^-+|-+$/gu, '') || 'unknown';
}

function formatExportTimestamp(timestamp: string | null): string {
  return sanitizeFilenameSegment((timestamp ?? 'no-timestamp').replaceAll(':', '-').replaceAll('.', '-'));
}

export function buildExportFilename(
  serverName: string,
  databaseId: string,
  comparisonWindow: ComparisonWindow,
  sessionId: number | null,
  timestamp: string | null,
  isStale: boolean
): string {
  const filename = [
    'tablescope',
    sanitizeFilenameSegment(serverName),
    sanitizeFilenameSegment(databaseId),
    comparisonWindow,
    sessionId === null ? 'all-sessions' : `session-${String(sessionId)}`,
    formatExportTimestamp(timestamp)
  ].join('_');

  return `${filename}${isStale ? '_STALE' : ''}.csv`;
}

export function buildExportCsv(displayRows: readonly DisplayRow[]): string {
  const header = ['table_name', 'reads', 'creates', 'updates', 'deletes', 'total', 'threshold_status'];
  const lines = displayRows.map((entry) =>
    [
      entry.row.table_name,
      // Blank, because 0 would say that there was no activity
      ...(entry.row.counted === false
        ? ['', '', '', '', '']
        : [entry.row.reads, entry.row.creates, entry.row.updates, entry.row.deletes, entry.row.total]),
      getThresholdStatus(entry.rowSeverity)
    ]
      .map((value) => escapeCsvValue(value))
      .join(',')
  );

  return [header.join(','), ...lines].join('\n');
}

export function downloadCsvFile(csvContent: string, filename: string): void {
  const blob = new Blob([csvContent], { type: 'text/csv;charset=utf-8' });
  const objectUrl = globalThis.URL.createObjectURL(blob);
  const anchor = globalThis.document.createElement('a');
  anchor.href = objectUrl;
  anchor.download = filename;
  anchor.click();
  globalThis.URL.revokeObjectURL(objectUrl);
}
