import { Component, input, output } from '@angular/core';
import type { SessionEntry } from '../../core/session-store.service';
import { AUTO_REFRESH_INTERVALS, type AutoRefreshIntervalSeconds } from '../../core/preferences-store.service';
import type { ComparisonWindow } from '../../core/stats.service';
import { SessionSelectorDropdownComponent } from './session-selector-dropdown.component';

@Component({
  selector: 'app-controls-bar',
  template: `
    <header class="monitor-page__controls" aria-label="Monitor controls">
      <div class="monitor-page__controls-left">
        <label class="monitor-page__field monitor-page__field--search">
          <span class="sr-only">Filter tables</span>
          <input
            class="search-input"
            type="search"
            [value]="searchTerm()"
            (input)="handleSearchChange($event)"
            placeholder="Filter tables…"
            aria-label="Filter tables"
          />
        </label>

        <app-session-selector-dropdown
          [selectedSessionId]="selectedSessionId()"
          [sessions]="sessions()"
          (sessionSelect)="sessionSelect.emit($event)"
        />

        <label class="monitor-page__field monitor-page__field--select">
          <span class="sr-only">Comparison window</span>
          <select
            class="monitor-select"
            [value]="comparisonWindow()"
            (change)="handleComparisonWindowChange($event)"
            aria-label="Comparison window"
          >
            <option value="since_last_refresh">Since Last Refresh</option>
            <option value="since_reset">Since Reset</option>
            <option value="since_database_start">Since Database Start</option>
          </select>
        </label>

        <label class="toggle-label">
          <input
            type="checkbox"
            [checked]="hideInactive()"
            (change)="handleHideInactiveChange($event)"
          />
          <span>Hide inactive</span>
        </label>

        @if (indexActivitySupported()) {
          <label class="toggle-label">
            <input type="checkbox" [checked]="indexActivity()" (change)="handleIndexActivityChange($event)" />
            Index activity
          </label>
        }
      </div>

      <div class="monitor-page__controls-right">
        <button
          #thresholdsButton
          type="button"
          class="monitor-button monitor-button--thresholds button-secondary"
          (click)="thresholdsButton.focus(); thresholdToggle.emit()"
          [attr.aria-expanded]="thresholdPanelOpen()"
          aria-controls="threshold-panel"
        >
          Thresholds
        </button>
        <span class="monitor-page__divider" aria-hidden="true"></span>
        <label class="monitor-page__field monitor-page__field--select monitor-page__field--auto-refresh">
          <span class="sr-only">Auto-refresh interval</span>
          <select
            class="monitor-select"
            (change)="handleAutoRefreshChange($event)"
            aria-label="Auto-refresh interval"
          >
            <!-- A value on the select would be set before its options are there -->
            @for (interval of autoRefreshIntervals; track interval) {
              <option [value]="interval" [selected]="interval === autoRefreshIntervalSeconds()">
                {{ interval === 0 ? 'Auto-refresh off' : 'Every ' + interval + ' seconds' }}
              </option>
            }
          </select>
        </label>
        <button 
          type="button" 
          class="monitor-button button-primary" 
          (click)="refreshData.emit()"
          [disabled]="loading()"
        >
          ↻ Refresh
        </button>
        <button type="button" class="monitor-button button-secondary" (click)="resetBaseline.emit()">Reset</button>
        <button type="button" class="monitor-button button-secondary" (click)="exportCsv.emit()" [disabled]="!canExport()">↓ Export</button>
      </div>
    </header>
  `,
  imports: [SessionSelectorDropdownComponent],
  styleUrl: './controls-bar.component.css'
})
export class ControlsBarComponent {
  protected readonly autoRefreshIntervals = AUTO_REFRESH_INTERVALS;

  readonly searchTerm = input<string>('');
  readonly selectedSessionId = input<number | null>(null);
  readonly sessions = input<readonly SessionEntry[]>([]);
  readonly comparisonWindow = input<ComparisonWindow>('since_last_refresh');
  readonly hideInactive = input<boolean>(false);
  readonly indexActivitySupported = input(false);
  readonly indexActivity = input(false);
  readonly autoRefreshIntervalSeconds = input<AutoRefreshIntervalSeconds>(0);
  readonly thresholdPanelOpen = input<boolean>(false);
  readonly loading = input<boolean>(false);
  readonly canExport = input<boolean>(true);

  readonly searchTermChange = output<string>();
  readonly sessionSelect = output<number | null>();
  readonly comparisonWindowChange = output<ComparisonWindow>();
  readonly hideInactiveChange = output<boolean>();
  readonly indexActivityChange = output<boolean>();
  readonly autoRefreshIntervalChange = output<AutoRefreshIntervalSeconds>();
  readonly thresholdToggle = output();
  readonly refreshData = output();
  readonly resetBaseline = output();
  readonly exportCsv = output();

  protected handleSearchChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLInputElement)) {
      return;
    }

    this.searchTermChange.emit(target.value);
  }

  protected handleComparisonWindowChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLSelectElement)) {
      return;
    }

    this.comparisonWindowChange.emit(target.value as ComparisonWindow);
  }

  protected handleHideInactiveChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLInputElement)) {
      return;
    }

    this.hideInactiveChange.emit(target.checked);
  }

  protected handleIndexActivityChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLInputElement)) {
      return;
    }

    this.indexActivityChange.emit(target.checked);
  }

  protected handleAutoRefreshChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLSelectElement)) {
      return;
    }

    const intervalSeconds = AUTO_REFRESH_INTERVALS.find((value) => String(value) === target.value);
    if (intervalSeconds === undefined) {
      return;
    }

    this.autoRefreshIntervalChange.emit(intervalSeconds);
  }
}
