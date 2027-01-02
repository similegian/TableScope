import { HttpErrorResponse } from '@angular/common/http';
import { Injectable, computed, effect, inject, signal } from '@angular/core';
import { Subject, firstValueFrom } from 'rxjs';
import { takeUntil } from 'rxjs/operators';

import { ApiService, type IndexStatsResponseRow, type TableStatsResponse, type TableStatsResponseRow } from './api.service';
import { DatabaseStoreService } from './database-store.service';
import { IndexActivityService } from './index-activity.service';
import { describeRequestFailure } from './request-failure.utility';
import { ServerStoreService } from './server-store.service';
import { SessionStoreService, type SelectedSession } from './session-store.service';

export type ComparisonWindow = 'since_reset' | 'since_last_refresh' | 'since_database_start';

// Of a Reset that has to read new counters
export interface ResetReading {
  state: 'reading' | 'done' | 'failed';
  // When the data was read that the tables count from if it fails
  from: string;
}

export interface IndexDeltaRow {
  index_name: string;
  // Null if there are no numbers to show: none now, or none to compare with
  reads: number | null;
  counted?: false;
}

export interface TableDeltaRow {
  table_name: string;
  reads: number;
  creates: number;
  updates: number;
  deletes: number;
  total: number;
  // Only there if the database does not count the activity, so the zeros mean nothing
  counted?: false;
  // Only there if the current numbers include the indexes
  indexes?: readonly IndexDeltaRow[];
}

export interface IndexSnapshotRow {
  index_name: string;
  reads: number;
  counted?: false;
}

export interface TableSnapshotRow {
  table_name: string;
  reads: number;
  creates: number;
  updates: number;
  deletes: number;
  counted?: false;
  indexes?: readonly IndexSnapshotRow[];
}

function isCounter(value: number): boolean {
  return Number.isInteger(value) && value >= 0;
}

function parseIndexRow({ index_name, reads, counted }: IndexStatsResponseRow): IndexSnapshotRow {
  if (typeof index_name !== 'string' || index_name === '' || !isCounter(reads)) {
    throw new TypeError(`Invalid stats for index ${JSON.stringify(index_name)}.`);
  }

  return { index_name, reads, ...(counted === false && { counted }) };
}

// Throws if a value is missing or wrong. Showing it as zero would look like a table without activity
function parseTableRow({ table_name, reads, creates, updates, deletes, counted, indexes }: TableStatsResponseRow): TableSnapshotRow {
  const hasName = typeof table_name === 'string' && table_name.length > 0;
  if (!hasName || [reads, creates, updates, deletes].some((counter) => !isCounter(counter))) {
    throw new TypeError(`Invalid stats for table ${JSON.stringify(table_name)}.`);
  }

  const indexRows = indexes?.map((row) => parseIndexRow(row));
  if (indexRows !== undefined && new Set(indexRows.map((row) => row.index_name)).size !== indexRows.length) {
    throw new TypeError(`Table ${JSON.stringify(table_name)} has the same index twice.`);
  }

  return {
    table_name,
    reads,
    creates,
    updates,
    deletes,
    ...(counted === false && { counted }),
    ...(indexRows !== undefined && { indexes: indexRows })
  };
}

function parseTables({ tables }: TableStatsResponse): TableSnapshotRow[] {
  if (!Array.isArray(tables)) {
    throw new TypeError('Invalid stats response.');
  }

  return tables.map((row) => parseTableRow(row));
}

function withoutIndexes(row: TableSnapshotRow): TableSnapshotRow {
  const copy = { ...row };
  delete copy.indexes;
  return copy;
}

function createSnapshotMap(rows: readonly TableSnapshotRow[]): Map<string, TableSnapshotRow> {
  return new Map(rows.map((row) => [row.table_name, row]));
}

function clampDelta(currentValue: number, baselineValue: number): number {
  return Math.max(0, currentValue - baselineValue);
}

// A baseline row without indexes was read without them, so there is nothing to compare with
function createIndexDeltaRows(
  currentIndexes: readonly IndexSnapshotRow[],
  baselineRow: TableSnapshotRow | undefined
): IndexDeltaRow[] {
  const baselineReads = new Map(baselineRow?.indexes?.map((index) => [index.index_name, index.reads]));
  const unknown = baselineRow !== undefined && baselineRow.indexes === undefined;
  return currentIndexes.map((index) => ({
    ...index,
    reads: unknown ? null : clampDelta(index.reads, baselineReads.get(index.index_name) ?? 0)
  }));
}

function createDeltaRow(
  currentRow: TableSnapshotRow,
  baselineRow: TableSnapshotRow | undefined
): TableDeltaRow {
  const reads = clampDelta(currentRow.reads, baselineRow?.reads ?? 0);
  const creates = clampDelta(currentRow.creates, baselineRow?.creates ?? 0);
  const updates = clampDelta(currentRow.updates, baselineRow?.updates ?? 0);
  const deletes = clampDelta(currentRow.deletes, baselineRow?.deletes ?? 0);

  return {
    table_name: currentRow.table_name,
    reads,
    creates,
    updates,
    deletes,
    total: reads + creates + updates + deletes,
    ...(currentRow.counted === false && { counted: currentRow.counted }),
    ...(currentRow.indexes !== undefined && { indexes: createIndexDeltaRows(currentRow.indexes, baselineRow) })
  };
}

function createDeltaRows(
  currentRows: readonly TableSnapshotRow[],
  baselineRows: readonly TableSnapshotRow[]
): TableDeltaRow[] {
  const baselineByTableName = createSnapshotMap(baselineRows);
  const deltaRows: TableDeltaRow[] = currentRows.map((currentRow) =>
    createDeltaRow(currentRow, baselineByTableName.get(currentRow.table_name))
  );

  deltaRows.sort(
    (leftRow, rightRow) => rightRow.total - leftRow.total || leftRow.table_name.localeCompare(rightRow.table_name)
  );

  return deltaRows;
}

// Databases give the number of an ended session to a new one. False if either start is unknown
function isOtherSession(selected: SelectedSession | null, startedAt: string | undefined): boolean {
  const selectedStart = selected?.started_at ?? null;
  return selectedStart !== null && startedAt !== undefined && selectedStart !== startedAt;
}

function createEmptySnapshot(): readonly TableSnapshotRow[] {
  return [];
}

@Injectable({
  providedIn: 'root'
})
export class StatsService {
  private readonly apiService = inject(ApiService);
  private readonly serverStore = inject(ServerStoreService);
  private readonly databaseStore = inject(DatabaseStoreService);
  private readonly sessionStore = inject(SessionStoreService);
  private readonly indexActivity = inject(IndexActivityService);

  private readonly currentRowsState = signal<readonly TableSnapshotRow[]>(createEmptySnapshot());
  private readonly resetBaselineState = signal<readonly TableSnapshotRow[]>(createEmptySnapshot());
  private readonly lastRefreshBaselineState = signal<readonly TableSnapshotRow[]>(createEmptySnapshot());
  private readonly comparisonWindowState = signal<ComparisonWindow>('since_reset');
  private readonly loadingState = signal(false);
  private readonly staleState = signal(false);
  private readonly errorMessageState = signal<string | null>(null);
  private readonly lastSuccessfulRefreshAtState = signal<string | null>(null);
  private readonly countingRestartedAtState = signal<string | null>(null);
  private readonly resetReadingState = signal<ResetReading | null>(null);
  private countingSince: string | null = null;
  // Cancels the request in progress
  private readonly cancelRequest = new Subject<void>();
  // Cancels the reading for a Reset
  private readonly cancelResetReading = new Subject<void>();
  private shownSelection: string | null = null;

  public readonly rows = computed(() => createDeltaRows(this.currentRowsState(), this.baselineRows()));

  public readonly comparisonWindow = this.comparisonWindowState.asReadonly();
  public readonly loading = this.loadingState.asReadonly();
  public readonly isStale = this.staleState.asReadonly();
  public readonly errorMessage = this.errorMessageState.asReadonly();
  public readonly lastSuccessfulRefreshAt = this.lastSuccessfulRefreshAtState.asReadonly();
  // Set if the database started counting again while its activity was shown, until the next reset
  public readonly countingRestartedAt = this.countingRestartedAtState.asReadonly();
  // Null unless the last Reset had to read new counters. 'done' only lasts until the next refresh
  public readonly resetReading = this.resetReadingState.asReadonly();

  public constructor() {
    effect(() => {
      this.clearWhenSelectionChanged();
    });
  }

  public async refresh(): Promise<void> {
    // Effects run later, so clear now or the effect would cancel the request made below
    this.clearWhenSelectionChanged();

    const activeServer = this.serverStore.activeServer();
    const activeDatabase = this.databaseStore.activeDatabase();
    const selectedSession = this.sessionStore.selectedSession();

    if (activeServer === null || activeDatabase === null) {
      this.errorMessageState.set('Select a server and database before loading monitor data.');
      this.loadingState.set(false);
      return;
    }

    this.cancelRequest.next();
    this.loadingState.set(true);
    this.errorMessageState.set(null);

    const indexes = this.indexActivity.enabled();
    if (indexes) {
      void this.indexActivity.loadIndexes();
    }

    try {
      const response = await firstValueFrom(
        this.apiService
          .getTableStats(activeServer.baseUrl, activeDatabase.db_id, selectedSession?.session_id ?? null, indexes)
          .pipe(takeUntil(this.cancelRequest)),
        { defaultValue: 'cancelled' as const }
      );
      if (response === 'cancelled') {
        // Whoever cancelled it has already updated the state
        return;
      }

      if (typeof response.timestamp !== 'string' || response.timestamp === '') {
        throw new TypeError('Invalid stats timestamp.');
      }

      if (isOtherSession(selectedSession, response.session_started_at)) {
        this.rejectRefresh('The selected session has ended, and its number belongs to another one now.');
        return;
      }

      const tables = parseTables(response);
      this.lastRefreshBaselineState.set(this.currentRowsState());
      this.checkCountingSince(response.counting_since ?? null);
      this.currentRowsState.set(tables);
      this.lastSuccessfulRefreshAtState.set(response.timestamp);
      this.staleState.set(false);
      if (this.resetReadingState()?.state === 'done') {
        this.resetReadingState.set(null);
      }
    } catch (error) {
      this.logRefreshFailure(error);
      this.staleState.set(true);
      this.errorMessageState.set(`Could not refresh table activity data. ${describeRequestFailure(error)}`);
    }

    this.loadingState.set(false);
  }

  // Keeps the last data as stale, because newer data is not there or may be of something else
  public rejectRefresh(message: string): void {
    this.cancelRequest.next();
    this.loadingState.set(false);
    this.staleState.set(true);
    this.errorMessageState.set(message);
  }

  public resetBaseline(): void {
    this.cancelResetReading.next();
    const rows = this.currentRowsState();
    this.countingRestartedAtState.set(null);

    // Index activity that is switched on later has to count from this Reset too, and its numbers have to fit those of the
    // tables. The last data has no current index counters, so both need a new reading. Before the first data, both are zero
    const needsReading = this.indexActivity.supported() && rows.length > 0
      && (!this.indexActivity.enabled() || rows.some((row) => row.indexes === undefined));
    if (!needsReading) {
      this.resetReadingState.set(null);
      this.resetBaselineState.set(rows);
      return;
    }

    // Until the reading is there, and if it fails, the tables start from the last data and the indexes are unknown
    this.resetBaselineState.set(rows.map((row) => withoutIndexes(row)));
    // There is data, or no reading would be needed
    void this.readResetBaseline(this.lastSuccessfulRefreshAt() ?? '');
  }

  public setComparisonWindow(comparisonWindow: ComparisonWindow): void {
    this.comparisonWindowState.set(comparisonWindow);
  }

  // Clears the data for a new selection. The comparison window is a user preference, so it stays.
  private clearState(): void {
    const emptySnapshot = createEmptySnapshot();
    this.currentRowsState.set(emptySnapshot);
    this.resetBaselineState.set(emptySnapshot);
    this.lastRefreshBaselineState.set(emptySnapshot);
    this.loadingState.set(false);
    this.staleState.set(false);
    this.errorMessageState.set(null);
    this.lastSuccessfulRefreshAtState.set(null);
    this.countingRestartedAtState.set(null);
    this.resetReadingState.set(null);
    this.countingSince = null;
    this.cancelRequest.next();
    this.cancelResetReading.next();
  }

  // Starts tables and indexes of the Reset that was just made from one reading
  private async readResetBaseline(from: string): Promise<void> {
    const activeServer = this.serverStore.activeServer();
    const activeDatabase = this.databaseStore.activeDatabase();
    const selectedSession = this.sessionStore.selectedSession();
    if (activeServer === null || activeDatabase === null) {
      return;
    }

    this.resetReadingState.set({ state: 'reading', from });
    try {
      const response = await firstValueFrom(
        this.apiService
          .getTableStats(activeServer.baseUrl, activeDatabase.db_id, selectedSession?.session_id ?? null, true)
          .pipe(takeUntil(this.cancelResetReading)),
        { defaultValue: 'cancelled' as const }
      );
      if (response === 'cancelled') {
        // Whoever cancelled it has already updated the state
        return;
      }

      // Counters of another session, or from after a restart, are no baseline
      const tables = parseTables(response);
      // No tables at all, as for an ended session, or none with indexes, as when the server may not read them just now
      const usable = !isOtherSession(selectedSession, response.session_started_at)
        && (response.counting_since ?? this.countingSince) === this.countingSince
        && tables.some((row) => row.indexes !== undefined);
      if (usable) {
        // A table that the reading lacks keeps its old start
        const read = new Set(tables.map((row) => row.table_name));
        this.resetBaselineState.update((rows) => [...tables, ...rows.filter((row) => !read.has(row.table_name))]);
        this.resetReadingState.set({ state: 'done', from });
        return;
      }
    } catch (error) {
      this.logRefreshFailure(error);
    }

    this.resetReadingState.set({ state: 'failed', from });
  }

  // Compared with counters from before a restart, new activity would look like none
  private checkCountingSince(countingSince: string | null): void {
    if (countingSince !== null && this.countingSince !== null && countingSince !== this.countingSince) {
      this.cancelResetReading.next();
      this.resetBaselineState.set(createEmptySnapshot());
      this.lastRefreshBaselineState.set(createEmptySnapshot());
      this.countingRestartedAtState.set(countingSince);
      this.resetReadingState.set(null);
    }
    this.countingSince = countingSince ?? this.countingSince;
  }

  private clearWhenSelectionChanged(): void {
    const selection = [
      this.serverStore.selectionVersion(),
      this.databaseStore.selectionVersion(),
      this.sessionStore.selectionVersion()
    ].join('/');
    if (selection !== this.shownSelection) {
      this.shownSelection = selection;
      this.clearState();
    }
  }

  private baselineRows(): readonly TableSnapshotRow[] {
    switch (this.comparisonWindowState()) {
      case 'since_database_start': {
        return createEmptySnapshot();
      }
      case 'since_last_refresh': {
        return this.lastRefreshBaselineState();
      }
      default: {
        return this.resetBaselineState();
      }
    }
  }

  private logRefreshFailure(error: unknown): void {
    if (error instanceof HttpErrorResponse) {
      const serverErrorMessage = this.readServerErrorMessage(error.error);

      console.error('Stats refresh request failed.', {
        status: error.status,
        error: serverErrorMessage ?? error.message
      });
      return;
    }

    if (error instanceof TypeError) {
      console.error('Stats refresh response was malformed.', error);
      return;
    }

    console.error('Stats refresh request failed.', error);
  }

  private readServerErrorMessage(errorBody: unknown): string | null {
    if (typeof errorBody === 'string') {
      return errorBody;
    }

    if (typeof errorBody !== 'object' || errorBody === null) {
      return null;
    }

    const errorRecord = errorBody as Record<string, unknown>;
    return typeof errorRecord['error'] === 'string' ? errorRecord['error'] : null;
  }
}
