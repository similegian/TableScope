import { ChangeDetectionStrategy, Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import type { TableDeltaRow } from '../../core/stats.service';
import type { ThresholdMatch, ThresholdMetric } from '../../core/threshold-store.service';
import { ActivityTableRowComponent } from './activity-table-row.component';
import type { DisplayRow } from './monitor-table.types';

@Component({
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [ActivityTableRowComponent],
  template: `
    <table>
      <tbody>
        <tr
          app-activity-table-row
          [entry]="entry"
          [getCellMatch]="getCellMatch"
          (pinToggle)="handlePinToggle($event)"
        ></tr>
      </tbody>
    </table>
  `
})
class HostActivityTableRowComponent {
  public entry: DisplayRow = {
    row: {
      table_name: 'order',
      reads: 0,
      creates: 2000,
      updates: 5,
      deletes: 0,
      total: 2005
    },
    pinned: true,
    rowSeverity: 'warning'
  };

  public lastPinnedTable: string | null = null;

  public getCellMatch = (row: TableDeltaRow, metric: ThresholdMetric): ThresholdMatch | null => {
    if (row.table_name === 'order' && metric === 'creates') {
      return {
        metric,
        severity: 'critical'
      };
    }

    return null;
  };

  public handlePinToggle(tableName: string): void {
    this.lastPinnedTable = tableName;
  }
}

describe('ActivityTableRowComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [HostActivityTableRowComponent]
    }).compileComponents();
  });

  it('applies row and cell classes and formats zero values as dash', () => {
    const fixture = TestBed.createComponent(HostActivityTableRowComponent);
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const row = nativeElement.querySelector('tr');
    if (!(row instanceof HTMLTableRowElement)) {
      throw new TypeError('Expected activity table row to be rendered.');
    }

    expect(row.className).toContain('activity-table__row--pinned');
    expect(row.className).toContain('activity-table__row--warning');

    const firstMetricCell = nativeElement.querySelector('td.metric-cell--reads .metric-value');
    if (!(firstMetricCell instanceof HTMLElement)) {
      throw new TypeError('Expected reads metric cell value to be present.');
    }
    expect(firstMetricCell.textContent.trim()).toBe('—');

    const createsCell = nativeElement.querySelector('td.metric-cell--creates');
    if (!(createsCell instanceof HTMLTableCellElement)) {
      throw new TypeError('Expected creates cell to be present.');
    }
    expect(createsCell.className).toContain('metric-cell--critical');

    const createsBadge = nativeElement.querySelector('td.metric-cell--creates .threshold-badge');
    if (!(createsBadge instanceof HTMLElement)) {
      throw new TypeError('Expected creates threshold badge to be present.');
    }
    expect(createsBadge.textContent.trim()).toBe('CRIT');
  });

  it('labels a threshold match in every metric column', () => {
    const fixture = TestBed.createComponent(HostActivityTableRowComponent);
    fixture.componentInstance.getCellMatch = (_row, metric): ThresholdMatch => ({ metric, severity: 'warning' });
    fixture.detectChanges();

    const cells = [...(fixture.nativeElement as HTMLElement).querySelectorAll('td')];
    expect(cells.map((cell) => cell.querySelector('.threshold-badge')?.textContent)).toEqual([
      'WARN', 'WARN', 'WARN', 'WARN', 'WARN'
    ]);
  });

  it('emits table name when pin button is clicked', () => {
    const fixture = TestBed.createComponent(HostActivityTableRowComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const pinButton = nativeElement.querySelector('button.pin-button');
    if (!(pinButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected pin button to be present.');
    }

    pinButton.click();

    expect(hostComponent.lastPinnedTable).toBe('order');
  });
});
