import { ChangeDetectionStrategy, Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import type { ThresholdMatch } from '../../core/threshold-store.service';
import { ActivityTableComponent } from './activity-table.component';
import type { DisplayRow, SortDirection, SortMetric } from './monitor-table.types';

@Component({
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [ActivityTableComponent],
  template: `
    <app-activity-table
      [rows]="rows"
      [loading]="loading"
      [filteredRowCount]="filteredRowCount"
      [sortMetric]="sortMetric"
      [sortDirection]="sortDirection"
      [getCellMatch]="getCellMatch"
      (sortMetricSelect)="handleSort($event)"
      (pinToggle)="handlePinToggle($event)"
    />
  `
})
class HostActivityTableComponent {
  public rows: readonly DisplayRow[] = [
    {
      row: {
        table_name: 'customer',
        reads: 12,
        creates: 3,
        updates: 4,
        deletes: 1,
        total: 20
      },
      pinned: true,
      rowSeverity: null
    },
    {
      row: {
        table_name: 'order',
        reads: 7,
        creates: 0,
        updates: 2,
        deletes: 0,
        total: 9
      },
      pinned: false,
      rowSeverity: 'warning'
    }
  ];

  public loading = false;
  public filteredRowCount = 2;
  public sortMetric: SortMetric = 'total';
  public sortDirection: SortDirection = 'desc';

  public lastSortMetric: SortMetric | null = null;
  public lastPinnedTable: string | null = null;

  public readonly getCellMatch = (): ThresholdMatch | null => null;

  public handleSort(metric: SortMetric): void {
    this.lastSortMetric = metric;
  }

  public handlePinToggle(tableName: string): void {
    this.lastPinnedTable = tableName;
  }
}

describe('ActivityTableComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [HostActivityTableComponent]
    }).compileComponents();
  });

  it('renders rows and emits sort metric from header button click', () => {
    const fixture = TestBed.createComponent(HostActivityTableComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const renderedRows = nativeElement.querySelectorAll('tbody tr');
    expect(renderedRows.length).toBe(2);

    const tableHeaderButton = nativeElement.querySelector('th .sort-button');
    if (!(tableHeaderButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected table header sort button to be present.');
    }

    tableHeaderButton.click();

    expect(hostComponent.lastSortMetric).toBe('table_name');
  });

  it.each([
    { sortMetric: 'total', sortDirection: 'desc', expected: [null, null, null, null, null, 'descending'] },
    { sortMetric: 'table_name', sortDirection: 'asc', expected: ['ascending', null, null, null, null, null] }
  ] as const)('tells screen readers that $sortMetric is sorted $sortDirection', ({ sortMetric, sortDirection, expected }) => {
    const fixture = TestBed.createComponent(HostActivityTableComponent);
    fixture.componentInstance.sortMetric = sortMetric;
    fixture.componentInstance.sortDirection = sortDirection;
    fixture.detectChanges();

    const headers = (fixture.nativeElement as HTMLElement).querySelectorAll('th[scope="col"]');
    expect(Array.from(headers, (header) => header.getAttribute('aria-sort'))).toEqual(expected);
  });

  it('names the table on each pin button', () => {
    const fixture = TestBed.createComponent(HostActivityTableComponent);
    fixture.detectChanges();

    const buttons = (fixture.nativeElement as HTMLElement).querySelectorAll('.pin-button');
    expect(Array.from(buttons, (button) => button.getAttribute('aria-label'))).toEqual(['Unpin customer', 'Pin order']);
  });

  it('renders placeholder when no rows are available and not loading', () => {
    const fixture = TestBed.createComponent(HostActivityTableComponent);
    const hostComponent = fixture.componentInstance;
    hostComponent.rows = [];
    hostComponent.filteredRowCount = 0;

    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const placeholder = nativeElement.querySelector('.placeholder-page');
    if (!(placeholder instanceof HTMLElement)) {
      throw new TypeError('Expected placeholder page to be present.');
    }
    expect(placeholder.textContent).toContain('No table activity available');
  });

  it('forwards row pin toggles from ActivityTableRow', () => {
    const fixture = TestBed.createComponent(HostActivityTableComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const firstPinButton = nativeElement.querySelector('button.pin-button');
    if (!(firstPinButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected pin button to be present.');
    }

    firstPinButton.click();

    expect(hostComponent.lastPinnedTable).toBe('customer');
  });
});
