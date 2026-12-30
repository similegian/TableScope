import { Component, computed, input } from '@angular/core';
import { FormatSummaryPipe } from '../../shared/pipes/format-summary.pipe';
import type { TableDeltaRow } from '../../core/stats.service';

function createTotalComputed(rows: () => readonly TableDeltaRow[], key: keyof Omit<TableDeltaRow, 'table_name' | 'total' | 'counted'>): () => number {
  return computed(() => rows().reduce((total, row) => total + row[key], 0));
}

@Component({
  selector: 'app-summary-totals-bar',
  imports: [FormatSummaryPipe],
  template: `
    <section class="summary-grid" aria-label="Activity totals">
      <article class="summary-card summary-card--reads">
        <h2>Reads</h2>
        <p class="summary-card__value">{{ known() ? (totalReads() | formatSummary) : '…' }}</p>
      </article>
      <article class="summary-card summary-card--creates">
        <h2>Creates</h2>
        <p class="summary-card__value">{{ known() ? (totalCreates() | formatSummary) : '…' }}</p>
      </article>
      <article class="summary-card summary-card--updates">
        <h2>Updates</h2>
        <p class="summary-card__value">{{ known() ? (totalUpdates() | formatSummary) : '…' }}</p>
      </article>
      <article class="summary-card summary-card--deletes">
        <h2>Deletes</h2>
        <p class="summary-card__value">{{ known() ? (totalDeletes() | formatSummary) : '…' }}</p>
      </article>
    </section>
  `,
  styleUrl: './summary-totals-bar.component.css'
})
export class SummaryTotalsBarComponent {
  readonly rows = input.required<readonly TableDeltaRow[]>();
  // False until the first data is there. Zeros would look like no activity
  readonly known = input(true);

  protected readonly totalReads = createTotalComputed(this.rows, 'reads');
  protected readonly totalCreates = createTotalComputed(this.rows, 'creates');
  protected readonly totalUpdates = createTotalComputed(this.rows, 'updates');
  protected readonly totalDeletes = createTotalComputed(this.rows, 'deletes');
}
