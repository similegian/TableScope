import { Component, input, output } from '@angular/core';
import { FormatTableCellPipe } from '../../shared/pipes/format-table-cell.pipe';

import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdMatch, ThresholdMetric } from '../../core/threshold-store.service';
import type { DisplayRow } from './monitor-table.types';

const METRIC_COLUMNS: readonly { metric: ThresholdMetric; label: string }[] = [
  { metric: 'reads', label: 'Reads' },
  { metric: 'creates', label: 'Creates' },
  { metric: 'updates', label: 'Updates' },
  { metric: 'deletes', label: 'Deletes' },
  { metric: 'total', label: 'Total' }
];

function getMetricClassName(metric: ThresholdMetric): string {
  return `metric-cell metric-cell--${metric}`;
}

@Component({
  selector: 'tr[app-activity-table-row]',
  imports: [FormatTableCellPipe],
  template: `
    <th scope="row" class="table-name-cell">
      @if (expandable()) {
        <button
          type="button"
          class="expand-button"
          (click)="expandToggle.emit(entry().row.table_name)"
          [attr.aria-expanded]="expanded()"
          [attr.aria-label]="'Indexes of ' + entry().row.table_name"
        >
          <span aria-hidden="true">{{ expanded() ? '▼' : '▶' }}</span>
        </button>
      }
      <button
        type="button"
        class="pin-button"
        (click)="pinToggle.emit(entry().row.table_name)"
        [attr.aria-label]="(entry().pinned ? 'Unpin ' : 'Pin ') + entry().row.table_name"
      >
        <span aria-hidden="true">📌</span>
      </button>
      <span>{{ entry().row.table_name }}</span>
    </th>
    @if (entry().row.counted === false) {
      <td class="not-counted-cell" [attr.colspan]="metricColumns.length">not counted</td>
    } @else {
      @for (column of metricColumns; track column.metric) {
        <td [class]="cellClassName(column.metric)">
          <span class="metric-cell__label">{{ column.label }}</span>
          <span [class]="valueClassName(entry().row[column.metric])">{{ entry().row[column.metric] | formatTableCell }}</span>
          @if (thresholdBadge(column.metric); as badge) {
            <span [class]="thresholdBadgeClassName(badge)">{{ badge }}</span>
          }
        </td>
      }
    }
  `,
  host: {
    '[class]': 'rowClassName()'
  }
})
export class ActivityTableRowComponent {
  readonly entry = input.required<DisplayRow>();
  readonly getCellMatch = input.required<(row: TableDeltaRow, metric: ThresholdMetric) => ThresholdMatch | null>();

  readonly expandable = input(false);
  readonly expanded = input(false);

  readonly pinToggle = output<string>();
  readonly expandToggle = output<string>();

  protected readonly metricColumns = METRIC_COLUMNS;

  protected rowClassName(): string {
    let className = 'activity-table__row';

    if (this.entry().pinned) {
      className += ' activity-table__row--pinned';
    }

    if (this.entry().rowSeverity === 'warning') {
      className += ' activity-table__row--warning';
    }

    if (this.entry().rowSeverity === 'critical') {
      className += ' activity-table__row--critical';
    }

    return className;
  }

  protected cellClassName(metric: ThresholdMetric): string {
    let className = getMetricClassName(metric);
    const thresholdMatch = this.getCellMatch()(this.entry().row, metric);

    if (thresholdMatch?.severity === 'warning') {
      className += ' metric-cell--warning';
    }

    if (thresholdMatch?.severity === 'critical') {
      className += ' metric-cell--critical';
    }

    return className;
  }

  protected thresholdBadge(metric: ThresholdMetric): string {
    const thresholdMatch = this.getCellMatch()(this.entry().row, metric);
    if (thresholdMatch === null) {
      return '';
    }

    return thresholdMatch.severity === 'critical' ? 'CRIT' : 'WARN';
  }

  protected thresholdBadgeClassName(badgeText: string): string {
    return badgeText.includes('CRIT') ? 'threshold-badge threshold-badge--critical' : 'threshold-badge threshold-badge--warning';
  }

  protected valueClassName(value: number): string {
    return value === 0 ? 'metric-value metric-value--zero' : 'metric-value';
  }
}
