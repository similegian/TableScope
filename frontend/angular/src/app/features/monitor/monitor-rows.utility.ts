import type { IndexEntry } from '../../core/api.service';
import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdSeverity } from '../../core/threshold-store.service';
import type { DisplayRow, IndexSection, PaginationState, SortDirection, SortMetric } from './monitor-table.types';

export interface DisplayRowOptions {
  searchTerm: string;
  hideInactive: boolean;
  // Index reads make a table active too
  indexActivity?: boolean;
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
      pinned || ((!options.hideInactive || isActive(row, options.indexActivity)) && row.table_name.toLowerCase().includes(searchTerm))
    );

  return sortRows(displayRows, options.sortMetric, options.sortDirection);
}

function isActive(row: TableDeltaRow, indexActivity = false): boolean {
  return row.total > 0 || (indexActivity && (row.indexes?.some((index) => (index.reads ?? 0) > 0) ?? false));
}

// The indexes of the list, most reads first. Those that are not counted or unknown come last
export function buildIndexSection(
  list: ReadonlyMap<string, readonly IndexEntry[]> | null,
  row: TableDeltaRow,
  hideInactive: boolean,
  failed = false
): IndexSection {
  const known = list?.get(row.table_name);
  // A name that is there twice is the same index, which is shown once
  const entries = (known ?? []).filter((entry, position) => known?.findIndex((other) => other.index_name === entry.index_name) === position);
  const deltas = new Map(row.indexes?.map((index) => [index.index_name, index]));
  const all = entries.map((entry) => {
    const delta = deltas.get(entry.index_name);
    return { ...entry, reads: delta?.reads ?? null, ...(delta?.counted === false && { counted: delta.counted }) };
  });
  const order = (index: (typeof all)[number]): number => (index.counted === false ? -2 : (index.reads ?? -1));
  const rows = all
    .filter((index) => !hideInactive || (index.counted !== false && index.reads !== 0))
    .toSorted((left, right) => order(right) - order(left) || left.index_name.localeCompare(right.index_name));

  let message: string | null = null;
  if (list === null) {
    message = failed ? 'The indexes could not be loaded.' : 'Loading indexes...';
  } else if (known === undefined) {
    // The table is newer than the list, which is not the same as having no indexes
    message = 'The indexes of this table are not known.';
  } else if (entries.length === 0) {
    message = 'No indexes';
  } else if (rows.length === 0) {
    message = 'No index reads';
  }

  return { message, rows, notCounted: all.filter((index) => index.counted === false).length };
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
