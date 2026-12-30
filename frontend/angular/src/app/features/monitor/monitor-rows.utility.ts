import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdSeverity } from '../../core/threshold-store.service';
import type { DisplayRow, PaginationState, SortDirection, SortMetric } from './monitor-table.types';

export interface DisplayRowOptions {
  searchTerm: string;
  hideInactive: boolean;
  sortMetric: SortMetric;
  sortDirection: SortDirection;
  isPinned: (tableName: string) => boolean;
  getSeverity: (row: TableDeltaRow) => ThresholdSeverity | null;
}

// Returns the rows to show, in order. Pinned rows come first and are never filtered out
export function getDisplayRows(rows: readonly TableDeltaRow[], options: DisplayRowOptions): DisplayRow[] {
  const searchTerm = options.searchTerm.trim().toLowerCase();
  const displayRows = rows
    .map((row) => ({ row, pinned: options.isPinned(row.table_name), rowSeverity: options.getSeverity(row) }))
    .filter(({ row, pinned }) =>
      pinned || ((!options.hideInactive || row.total > 0) && row.table_name.toLowerCase().includes(searchTerm))
    );

  return sortRows(displayRows, options.sortMetric, options.sortDirection);
}

function sortRows(rows: readonly DisplayRow[], sortMetric: SortMetric, sortDirection: SortDirection): DisplayRow[] {
  const direction = sortDirection === 'asc' ? 1 : -1;

  const sortedRows = [...rows];

  sortedRows.sort((leftEntry, rightEntry) => {
    if (leftEntry.pinned !== rightEntry.pinned) {
      return leftEntry.pinned ? -1 : 1;
    }

    if (sortMetric === 'table_name') {
      return leftEntry.row.table_name.localeCompare(rightEntry.row.table_name) * direction;
    }

    const metricDifference = (leftEntry.row[sortMetric] - rightEntry.row[sortMetric]) * direction;
    return metricDifference === 0 ? leftEntry.row.table_name.localeCompare(rightEntry.row.table_name) : metricDifference;
  });

  return sortedRows;
}

export function buildPagination(totalRows: number, pageSize: number, pageIndex: number): PaginationState {
  const totalPages = Math.max(1, Math.ceil(totalRows / pageSize));
  const normalizedPageIndex = Math.min(pageIndex, totalPages - 1);
  const startRow = totalRows === 0 ? 0 : normalizedPageIndex * pageSize + 1;
  const endRow = Math.min(totalRows, (normalizedPageIndex + 1) * pageSize);

  return {
    totalRows,
    pageSize,
    pageIndex: normalizedPageIndex,
    totalPages,
    startRow,
    endRow
  };
}
