import { TestBed } from '@angular/core/testing';

import type { TableDeltaRow } from '../../core/stats.service';
import { SummaryTotalsBarComponent } from './summary-totals-bar.component';

function row(reads: number, creates: number, updates: number, deletes: number): TableDeltaRow {
  return { table_name: 'customer', reads, creates, updates, deletes, total: reads + creates + updates + deletes };
}

function render(rows: readonly TableDeltaRow[]): { cards: () => (string | undefined)[][]; show: (next: readonly TableDeltaRow[]) => void } {
  const fixture = TestBed.createComponent(SummaryTotalsBarComponent);
  const show = (next: readonly TableDeltaRow[]): void => {
    fixture.componentRef.setInput('rows', next);
    fixture.detectChanges();
  };
  const cards = (): (string | undefined)[][] =>
    [...(fixture.nativeElement as HTMLElement).querySelectorAll('[aria-label="Activity totals"] .summary-card')].map((card) => [
      card.querySelector('h2')?.textContent,
      card.querySelector('.summary-card__value')?.textContent
    ]);
  show(rows);
  return { cards, show };
}

describe('SummaryTotalsBarComponent', () => {
  it('adds up each kind of activity, shortening large numbers', () => {
    const { cards } = render([row(500_000, 5000, 100, 1), row(800_000, 8000, 134, 2)]);
    expect(cards()).toEqual([['Reads', '1.3M'], ['Creates', '13.0K'], ['Updates', '234'], ['Deletes', '3']]);
  });

  it('shows zeros when there are no tables', () => {
    expect(render([]).cards()).toEqual([['Reads', '0'], ['Creates', '0'], ['Updates', '0'], ['Deletes', '0']]);
  });

  it('follows the rows when they change', () => {
    const { cards, show } = render([row(1, 2, 3, 4)]);
    show([row(10, 20, 30, 40), row(1, 1, 1, 1)]);
    expect(cards().map(([, value]) => value)).toEqual(['11', '21', '31', '41']);
  });
});
