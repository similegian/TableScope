import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdSeverity } from '../../core/threshold-store.service';

export type SortMetric = 'table_name' | 'reads' | 'creates' | 'updates' | 'deletes' | 'total';

export type SortDirection = 'asc' | 'desc';

export interface DisplayRow {
  row: TableDeltaRow;
  pinned: boolean;
  rowSeverity: ThresholdSeverity | null;
}

export interface PaginationState {
  totalRows: number;
  pageSize: number;
  pageIndex: number;
  totalPages: number;
  startRow: number;
  endRow: number;
}
