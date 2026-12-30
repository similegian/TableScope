import { Component, input, output } from '@angular/core';

import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdMatch, ThresholdMetric } from '../../core/threshold-store.service';
import { ActivityTableRowComponent } from './activity-table-row.component';
import type { DisplayRow, SortDirection, SortMetric } from './monitor-table.types';

@Component({
  selector: 'app-activity-table',
  template: `
    @if (!loading() && filteredRowCount() === 0) {
      <section class="placeholder-page" aria-label="No table activity data">
        @if (totalRowCount() > 0) {
          <h2>No tables match</h2>
          <p>Change the filter or turn off Hide inactive to see more tables.</p>
        } @else {
          <h2>No table activity available</h2>
          @if (oneSession()) {
            <p>The server has no numbers for the selected session. It may have just ended.</p>
          } @else {
            <p>No table activity data is available for this database.</p>
          }
        }
      </section>
    } @else {
      <div class="table-wrapper" aria-label="Scrollable activity table">
        <table class="activity-table">
          <caption class="sr-only">Table activity by table</caption>
          <thead>
            <tr>
              <th scope="col" class="activity-table__table-column" [attr.aria-sort]="ariaSort('table_name')">
                <button type="button" [class]="sortButtonClassName('table_name', false)" (click)="sortMetricSelect.emit('table_name')">
                  Table <span class="sort-icon" aria-hidden="true">{{ sortIndicator('table_name') }}</span>
                </button>
              </th>
              <th scope="col" class="activity-table__numeric-column" [attr.aria-sort]="ariaSort('reads')">
                <button type="button" [class]="sortButtonClassName('reads', true)" (click)="sortMetricSelect.emit('reads')">
                  Reads <span class="sort-icon" aria-hidden="true">{{ sortIndicator('reads') }}</span>
                </button>
              </th>
              <th scope="col" class="activity-table__numeric-column" [attr.aria-sort]="ariaSort('creates')">
                <button type="button" [class]="sortButtonClassName('creates', true)" (click)="sortMetricSelect.emit('creates')">
                  Creates <span class="sort-icon" aria-hidden="true">{{ sortIndicator('creates') }}</span>
                </button>
              </th>
              <th scope="col" class="activity-table__numeric-column" [attr.aria-sort]="ariaSort('updates')">
                <button type="button" [class]="sortButtonClassName('updates', true)" (click)="sortMetricSelect.emit('updates')">
                  Updates <span class="sort-icon" aria-hidden="true">{{ sortIndicator('updates') }}</span>
                </button>
              </th>
              <th scope="col" class="activity-table__numeric-column" [attr.aria-sort]="ariaSort('deletes')">
                <button type="button" [class]="sortButtonClassName('deletes', true)" (click)="sortMetricSelect.emit('deletes')">
                  Deletes <span class="sort-icon" aria-hidden="true">{{ sortIndicator('deletes') }}</span>
                </button>
              </th>
              <th scope="col" class="activity-table__numeric-column" [attr.aria-sort]="ariaSort('total')">
                <button type="button" [class]="sortButtonClassName('total', true)" (click)="sortMetricSelect.emit('total')">
                  Total <span class="sort-icon" aria-hidden="true">{{ sortIndicator('total') }}</span>
                </button>
              </th>
            </tr>
          </thead>
          <tbody>
            @for (entry of rows(); track entry.row.table_name) {
              <tr
                app-activity-table-row
                [entry]="entry"
                [getCellMatch]="getCellMatch()"
                (pinToggle)="pinToggle.emit($event)"
              ></tr>
            }
          </tbody>
        </table>
      </div>
    }
  `,
  imports: [ActivityTableRowComponent]
})
export class ActivityTableComponent {
  readonly rows = input.required<readonly DisplayRow[]>();
  readonly loading = input<boolean>(false);
  readonly oneSession = input<boolean>(false);
  readonly filteredRowCount = input.required<number>();
  readonly totalRowCount = input<number>(0);
  readonly sortMetric = input.required<SortMetric>();
  readonly sortDirection = input.required<SortDirection>();
  readonly getCellMatch = input.required<(row: TableDeltaRow, metric: ThresholdMetric) => ThresholdMatch | null>();

  readonly sortMetricSelect = output<SortMetric>();
  readonly pinToggle = output<string>();

  protected sortIndicator(metric: SortMetric): string {
    if (this.sortMetric() !== metric) {
      return '↕';
    }

    return this.sortDirection() === 'asc' ? '▲' : '▼';
  }

  protected ariaSort(metric: SortMetric): 'ascending' | 'descending' | null {
    if (this.sortMetric() !== metric) {
      return null;
    }

    return this.sortDirection() === 'asc' ? 'ascending' : 'descending';
  }

  protected sortButtonClassName(metric: SortMetric, numeric: boolean): string {
    let className = numeric ? 'sort-button sort-button--numeric' : 'sort-button';
    if (this.sortMetric() === metric) {
      className += ' sort-button--active';
    }

    return className;
  }
}
