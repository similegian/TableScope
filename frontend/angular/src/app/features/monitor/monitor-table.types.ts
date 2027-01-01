import type { IndexEntry } from '../../core/api.service';
import type { IndexDeltaRow, TableDeltaRow } from '../../core/stats.service';
import type { ThresholdSeverity } from '../../core/threshold-store.service';

export type SortMetric = 'table_name' | 'reads' | 'creates' | 'updates' | 'deletes' | 'total';

export type SortDirection = 'asc' | 'desc';

export interface DisplayRow {
  row: TableDeltaRow;
  pinned: boolean;
  rowSeverity: ThresholdSeverity | null;
}

export type IndexDisplayRow = IndexEntry & Pick<IndexDeltaRow, 'reads' | 'counted'>;

// What an expanded table shows
export interface IndexSection {
  // Why there are no rows
  message: string | null;
  rows: readonly IndexDisplayRow[];
  // Counted even if they are left out
  notCounted: number;
}

export interface PaginationState {
  totalRows: number;
  pageSize: number;
  pageIndex: number;
  totalPages: number;
  startRow: number;
  endRow: number;
}
