import { signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { FooterService, type FooterState } from './footer.service';

const initialState: FooterState = {
  pagination: { totalRows: 100, pageSize: 25, pageIndex: 0, totalPages: 4, startRow: 1, endRow: 25 },
  hasActiveThresholdRules: false,
  warningCount: 0,
  criticalCount: 0,
  isStale: false
};

describe('FooterService', () => {
  it('follows the state of the page that shows it, until that page hides it', () => {
    const footer = TestBed.inject(FooterService);
    const source = signal(initialState);
    expect(footer.state()).toBeNull();

    footer.show(source);
    expect(footer.state()).toEqual(initialState);

    source.set({ ...initialState, isStale: true });
    expect(footer.state()?.isStale).toBe(true);

    footer.hide();
    expect(footer.state()).toBeNull();
  });

  it('starts on the first page each time it is shown', () => {
    const footer = TestBed.inject(FooterService);
    footer.show(signal(initialState));
    footer.goToPage(2);
    expect(footer.pageIndex()).toBe(2);

    footer.show(signal(initialState));
    expect(footer.pageIndex()).toBe(0);
  });
});
