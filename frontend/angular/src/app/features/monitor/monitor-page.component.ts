import { Component } from '@angular/core';
import type { OnDestroy, OnInit } from '@angular/core';
import { computed, effect, inject, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

import { ApiService } from '../../core/api.service';
import { DatabaseStoreService } from '../../core/database-store.service';
import { FooterService, type FooterState } from '../../core/footer.service';
import { IndexActivityService } from '../../core/index-activity.service';
import { PinStoreService } from '../../core/pin-store.service';
import { PollingService } from '../../core/polling.service';
import { PreferencesStoreService, type AutoRefreshIntervalSeconds } from '../../core/preferences-store.service';
import { getSessionsFromResponse } from '../../core/session-response.utility';
import { ServerStoreService } from '../../core/server-store.service';
import { StatsService, type ComparisonWindow, type TableDeltaRow } from '../../core/stats.service';
import { SessionStoreService } from '../../core/session-store.service';
import {
  ThresholdStoreService,
  type ThresholdMatch,
  type ThresholdMetric,
  type ThresholdSeverity
} from '../../core/threshold-store.service';
import { FormatTimestampPipe } from '../../shared/pipes/format-timestamp.pipe';
import { ActivityTableComponent } from './activity-table.component';
import { ControlsBarComponent } from './controls-bar.component';
import { getAutoRefreshLabel } from './controls-bar.utility';
import { buildExportCsv, buildExportFilename, downloadCsvFile } from './monitor-export.utility';
import { buildPagination, getDisplayRows } from './monitor-rows.utility';
import type { SortDirection, SortMetric } from './monitor-table.types';
import { SummaryTotalsBarComponent } from './summary-totals-bar.component';
import { ThresholdPanelComponent } from './threshold-panel.component';

@Component({
  selector: 'app-monitor-page',
  template: `
    <h1 id="monitor-page-title" class="visually-hidden">Monitor</h1>
    <section class="monitor-page" aria-labelledby="monitor-page-title">
      @if (statsService.isStale() && statsService.lastSuccessfulRefreshAt(); as staleAt) {
        <div class="stale-banner" role="status" aria-live="polite">
          <span class="stale-banner__icon">⚠</span>
          <span>Data is stale — last successful refresh at {{ staleAt | formatTimestamp }}</span>
        </div>
      }

      <app-controls-bar
        [searchTerm]="searchTerm()"
        [canExport]="hasData()"
        [selectedSessionId]="sessionStore.activeSessionId()"
        [sessions]="sessionStore.sessions()"
        [comparisonWindow]="statsService.comparisonWindow()"
        [hideInactive]="preferencesStore.hideInactive()"
        [indexActivitySupported]="indexActivity.supported()"
        [indexActivity]="preferencesStore.indexActivity()"
        [autoRefreshIntervalSeconds]="preferencesStore.autoRefreshIntervalSeconds()"
        [thresholdPanelOpen]="thresholdPanelOpen()"
        [loading]="loading()"
        (searchTermChange)="handleSearchTermChange($event)"
        (sessionSelect)="handleSessionSelect($event)"
        (comparisonWindowChange)="handleComparisonWindowChange($event)"
        (hideInactiveChange)="handleHideInactiveChange($event)"
        (indexActivityChange)="handleIndexActivityChange($event)"
        (autoRefreshIntervalChange)="handleAutoRefreshIntervalChange($event)"
        (thresholdToggle)="toggleThresholdPanel()"
        (refreshData)="refresh()"
        (resetBaseline)="resetBaseline()"
        (exportCsv)="exportCsv()"
      />

      @if (thresholdPanelOpen()) {
        <app-threshold-panel (panelClose)="thresholdPanelOpen.set(false)" />
      }

      <div class="monitor-page__timestamp-bar">
        <!-- Screen readers announce a refresh the user asked for, not every automatic one -->
        <div class="monitor-page__refresh-status" [attr.aria-live]="preferencesStore.autoRefreshIntervalSeconds() === 0 ? 'polite' : 'off'">
          <!-- The last time stays during a refresh, so that the row does not flicker -->
          @if (statsService.lastSuccessfulRefreshAt(); as lastSuccessfulRefreshAt) {
            <p class="timestamp-text">Last updated <strong>{{ lastSuccessfulRefreshAt | formatTimestamp }}</strong></p>
          } @else if (loading()) {
            <p class="timestamp-text">Loading table activity…</p>
          }
        </div>

        <p class="timestamp-text">Window: <strong>{{ comparisonWindowLabel() }}</strong></p>
        <p class="timestamp-text">{{ autoRefreshLabel() }}</p>
      </div>

      @if (statsService.errorMessage(); as errorMessage) {
        <div class="status-panel status-panel--error" role="alert">
          <p>{{ errorMessage }}</p>
        </div>
      }

      @if (indexActivity.enabled() && indexActivity.errorMessage(); as indexError) {
        <div class="status-panel status-panel--error" role="alert">
          <p>{{ indexError }}</p>
        </div>
      }

      <!-- Always there, so that screen readers announce what appears in it -->
      <div class="monitor-page__reset-status" role="status">
        @if (statsService.resetReading(); as reset) {
          <p class="monitor-page__notice">
            @switch (reset.state) {
              @case ('reading') {
                Resetting… Wait until this is done before you start what you want to measure.
              }
              @case ('done') {
                Reset done.
              }
              @case ('failed') {
                The Reset could not read new counters. Tables count from the data of {{ reset.from | formatTimestamp }}, and indexes
                show … until the next Reset.
              }
            }
          </p>
        }
      </div>

      @if (statsService.countingRestartedAt(); as countingRestartedAt) {
        <p class="monitor-page__notice" role="status">
          The database started counting again at {{ countingRestartedAt | formatTimestamp }}, after a restart or a reset of its
          statistics. Earlier activity is not included.
        </p>
      }

      @if (notCountedTables() > 0) {
        <p class="monitor-page__notice">
          The database does not count the activity of {{ notCountedTables() }} of {{ statsService.rows().length }} tables. In
          OpenEdge, <code>-tablerangesize</code> sets how many it counts.
        </p>
      }

      <!-- If the first load fails, whether there is any activity is unknown, so only the error is shown -->
      @if (statsService.errorMessage() === null || hasData()) {
        <app-summary-totals-bar [rows]="visibleRows()" [known]="hasData()" />
        <app-activity-table
          [rows]="pagedRows()"
          [loading]="loading()"
          [oneSession]="sessionStore.activeSessionId() !== null"
          [filteredRowCount]="filteredRows().length"
          [totalRowCount]="statsService.rows().length"
          [sortMetric]="sortMetricState()"
          [sortDirection]="sortDirectionState()"
          [getCellMatch]="readCellMatch"
          [indexActivity]="indexActivity.enabled()"
          [indexes]="indexActivity.indexes()"
          [indexesFailed]="indexActivity.errorMessage() !== null"
          [expandedTables]="indexActivity.expandedTables()"
          [hideInactive]="preferencesStore.hideInactive()"
          (expandToggle)="indexActivity.toggleTable($event)"
          (sortMetricSelect)="setSort($event)"
          (pinToggle)="togglePin($event)"
        />
      }
    </section>
  `,
  imports: [ControlsBarComponent, SummaryTotalsBarComponent, ActivityTableComponent, ThresholdPanelComponent, FormatTimestampPipe],
  styleUrl: './monitor-page.component.css'
})
export class MonitorPageComponent implements OnInit, OnDestroy {
  private readonly apiService = inject(ApiService);
  private readonly serverStore = inject(ServerStoreService);
  private readonly databaseStore = inject(DatabaseStoreService);
  private readonly pollingService = inject(PollingService);
  private readonly pinStore = inject(PinStoreService);
  protected readonly preferencesStore = inject(PreferencesStoreService);
  protected readonly statsService = inject(StatsService);
  protected readonly sessionStore = inject(SessionStoreService);
  protected readonly indexActivity = inject(IndexActivityService);
  private readonly thresholdStore = inject(ThresholdStoreService);
  private readonly footerService = inject(FooterService);
  private readonly searchTermState = signal('');
  protected readonly sortMetricState = signal<SortMetric>('total');
  protected readonly sortDirectionState = signal<SortDirection>('desc');
  protected readonly thresholdPanelOpen = signal(false);
  private readonly loadingSessions = signal(false);
  protected readonly hasData = computed(() => this.statsService.lastSuccessfulRefreshAt() !== null);
  protected readonly loading = computed(() => this.loadingSessions() || this.statsService.loading());
  // Goes up with every request for the sessions, and when the page closes, so that older replies can be ignored
  private sessionsAttempt = 0;
  protected readonly readCellMatch = (row: TableDeltaRow, metric: ThresholdMetric): ThresholdMatch | null =>
    this.thresholdStore.getCellMatch(row, metric);

  protected readonly filteredRows = computed(() => getDisplayRows(this.statsService.rows(), {
    searchTerm: this.searchTermState(),
    hideInactive: this.preferencesStore.hideInactive(),
    indexActivity: this.indexActivity.enabled(),
    sortMetric: this.sortMetricState(),
    sortDirection: this.sortDirectionState(),
    isPinned: (tableName) => this.pinStore.isPinned(tableName),
    getSeverity: (row) => this.thresholdStore.getRowSeverity(row)
  }));
  protected readonly visibleRows = computed(() => this.filteredRows().map((entry) => entry.row));
  protected readonly pagination = computed(() =>
    buildPagination(this.filteredRows().length, this.preferencesStore.pageSize(), this.footerService.pageIndex())
  );
  protected readonly pagedRows = computed(() => {
    const { pageIndex, pageSize } = this.pagination();
    return this.filteredRows().slice(pageIndex * pageSize, (pageIndex + 1) * pageSize);
  });
  protected readonly notCountedTables = computed(() => this.statsService.rows().filter((row) => row.counted === false).length);
  protected readonly searchTerm = this.searchTermState.asReadonly();
  protected readonly autoRefreshLabel = computed(() =>
    getAutoRefreshLabel(this.preferencesStore.autoRefreshIntervalSeconds(), this.pollingService.secondsUntilRefresh())
  );

  private readonly footerState = computed<FooterState>(() => ({
    pagination: this.pagination(),
    hasActiveThresholdRules: this.thresholdStore.rules().length > 0,
    warningCount: this.countRows('warning'),
    criticalCount: this.countRows('critical'),
    isStale: this.statsService.isStale()
  }));

  public constructor() {
    effect(() => {
      this.statsService.setComparisonWindow(this.preferencesStore.comparisonWindow());
    });
  }

  public ngOnInit(): void {
    this.syncAutoRefresh();
    void this.refresh();
    this.footerService.show(this.footerState);
  }

  public ngOnDestroy(): void {
    this.sessionsAttempt += 1;
    this.pollingService.stop();
    this.footerService.hide();
  }

  protected async refresh(): Promise<void> {
    // The sessions come first, because the selected one may have ended
    this.loadingSessions.set(true);
    const result = await this.refreshSessions();
    if (result === 'replaced') {
      return;
    }

    this.loadingSessions.set(false);
    if (result === 'failed' && this.sessionStore.activeSessionId() !== null) {
      this.rejectUncheckedSession();
    } else {
      await this.statsService.refresh();
    }
  }

  protected resetBaseline(): void {
    this.statsService.resetBaseline();
  }

  protected handleSearchTermChange(searchTerm: string): void {
    this.searchTermState.set(searchTerm);
    this.footerService.goToPage(0);
  }

  protected handleSessionSelect(sessionId: number | null): void {
    this.sessionStore.selectSession(sessionId);
    void this.refresh();
  }

  protected handleHideInactiveChange(hideInactive: boolean): void {
    this.preferencesStore.setHideInactive(hideInactive);
    this.footerService.goToPage(0);
  }

  protected handleIndexActivityChange(indexActivity: boolean): void {
    this.preferencesStore.setIndexActivity(indexActivity);
    if (indexActivity) {
      this.indexActivity.forgetIndexes();
      void this.refresh();
    }
  }

  protected handleAutoRefreshIntervalChange(intervalSeconds: AutoRefreshIntervalSeconds): void {
    this.preferencesStore.setAutoRefreshIntervalSeconds(intervalSeconds);
    this.syncAutoRefresh();
  }

  protected toggleThresholdPanel(): void {
    this.thresholdPanelOpen.update((isOpen) => !isOpen);
  }

  protected setSort(metric: SortMetric): void {
    if (this.sortMetricState() === metric) {
      this.sortDirectionState.set(this.sortDirectionState() === 'asc' ? 'desc' : 'asc');
    } else {
      this.sortMetricState.set(metric);
      this.sortDirectionState.set(metric === 'table_name' ? 'asc' : 'desc');
    }
  }

  protected togglePin(tableName: string): void {
    this.pinStore.togglePin(tableName);
  }

  protected handleComparisonWindowChange(comparisonWindow: ComparisonWindow): void {
    this.preferencesStore.setComparisonWindow(comparisonWindow);
    if (comparisonWindow === 'since_last_refresh') {
      this.preferencesStore.setHideInactive(true);
    }
    this.footerService.goToPage(0);
  }

  protected comparisonWindowLabel(): string {
    switch (this.statsService.comparisonWindow()) {
      case 'since_database_start': {
        return 'Since Database Start';
      }
      case 'since_reset': {
        return 'Since Reset';
      }
      default: {
        return 'Since Last Refresh';
      }
    }
  }

  protected exportCsv(): void {
    const activeServer = this.serverStore.activeServer();
    const activeDatabase = this.databaseStore.activeDatabase();
    if (activeServer === null || activeDatabase === null) {
      return;
    }

    const filename = buildExportFilename(
      activeServer.name,
      activeDatabase.db_id,
      this.statsService.comparisonWindow(),
      this.sessionStore.activeSessionId(),
      this.statsService.lastSuccessfulRefreshAt(),
      this.statsService.isStale()
    );

    downloadCsvFile(buildExportCsv(this.filteredRows()), filename);
  }

  private countRows(severity: ThresholdSeverity): number {
    return this.filteredRows().filter((entry) => entry.rowSeverity === severity).length;
  }

  private syncAutoRefresh(): void {
    const intervalSeconds = this.preferencesStore.autoRefreshIntervalSeconds();
    if (intervalSeconds === 0) {
      this.pollingService.stop();
      return;
    }

    this.pollingService.start(intervalSeconds, () => {
      this.autoRefresh();
    });
  }

  private autoRefresh(): void {
    // Starting a refresh cancels the one in progress, so a slow server would never get to answer
    if (this.loading()) {
      return;
    }

    // The number of a session that ended can belong to someone else now, so check the chosen one first
    void (this.sessionStore.activeSessionId() === null ? this.statsService.refresh() : this.refresh());
  }

  // The selected session may have ended, and its number may belong to someone else now
  private rejectUncheckedSession(): void {
    this.statsService.rejectRefresh('Could not check that the selected session is still connected, so its activity was not refreshed.');
  }

  // Replaced means that a newer request took over or the page was closed
  private async refreshSessions(): Promise<'loaded' | 'failed' | 'replaced'> {
    this.sessionsAttempt += 1;
    const attempt = this.sessionsAttempt;
    const activeServer = this.serverStore.activeServer();
    const activeDatabase = this.databaseStore.activeDatabase();
    if (activeServer === null || activeDatabase === null) {
      return 'loaded';
    }

    try {
      const response = await firstValueFrom(this.apiService.getSessions(activeServer.baseUrl, activeDatabase.db_id));
      if (attempt !== this.sessionsAttempt) {
        return 'replaced';
      }
      this.sessionStore.setSessions(getSessionsFromResponse(response));
      return 'loaded';
    } catch {
      // The current list stays
      return attempt === this.sessionsAttempt ? 'failed' : 'replaced';
    }
  }
}
