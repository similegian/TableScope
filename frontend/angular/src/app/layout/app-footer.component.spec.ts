import { signal } from '@angular/core';
import { TestBed, type ComponentFixture } from '@angular/core/testing';

import { FooterService, type FooterState } from '../core/footer.service';
import { PreferencesStoreService } from '../core/preferences-store.service';
import { AppFooterComponent } from './app-footer.component';

const firstPage: FooterState = {
  pagination: { pageIndex: 0, pageSize: 25, totalPages: 4, totalRows: 100, startRow: 1, endRow: 25 },
  hasActiveThresholdRules: false,
  warningCount: 0,
  criticalCount: 0,
  isStale: false
};

describe('AppFooterComponent', () => {
  let fixture: ComponentFixture<AppFooterComponent>;
  let footer: FooterService;
  let element: HTMLElement;
  const state = signal(firstPage);

  // 100 tables, 25 to a page
  function show(changes: Partial<FooterState>): void {
    state.update((current) => ({ ...current, ...changes }));
    fixture.detectChanges();
  }

  function showPage(pageIndex: number, totalPages = 4): void {
    show({
      pagination: {
        pageIndex,
        pageSize: 25,
        totalPages,
        totalRows: totalPages * 25,
        startRow: pageIndex * 25 + 1,
        endRow: (pageIndex + 1) * 25
      }
    });
  }

  function enabledButtons(): (string | null)[] {
    return [...element.querySelectorAll<HTMLButtonElement>('.page-button')]
      .filter((button) => !button.disabled)
      .map((button) => button.getAttribute('aria-label'));
  }

  beforeEach(() => {
    footer = TestBed.inject(FooterService);
    globalThis.localStorage.clear();
    state.set(firstPage);
    footer.show(state);
    fixture = TestBed.createComponent(AppFooterComponent);
    element = fixture.nativeElement as HTMLElement;
  });

  it('appears only while a page has asked for it', () => {
    showPage(0);
    expect(element.querySelector('footer')).not.toBeNull();

    footer.hide();
    fixture.detectChanges();
    expect(element.querySelector('footer')).toBeNull();
  });

  it('says which tables are shown', () => {
    showPage(1);
    expect(element.querySelector('.app-footer__count')?.textContent).toBe('Showing 26–50 of 100 tables');
    expect(element.querySelector('.page-indicator')?.textContent).toBe('2 / 4');
  });

  it('counts threshold matches once there are rules', () => {
    showPage(0);
    expect(element.querySelector('.app-footer__thresholds')).toBeNull();

    show({ hasActiveThresholdRules: true, warningCount: 3, criticalCount: 1 });
    expect([...element.querySelectorAll('.app-footer__threshold')].map((entry) => entry.textContent.trim())).toEqual([
      '3 warnings',
      '1 critical'
    ]);
  });

  it('announces stale data', () => {
    showPage(0);
    expect(element.querySelector('[role="status"]')).toBeNull();

    show({ isStale: true });
    expect(element.querySelector('[role="status"]')?.textContent).toBe('Stale data');
  });

  it('enables only the page buttons that lead somewhere', () => {
    showPage(0);
    expect(enabledButtons()).toEqual(['Next page', 'Last page']);
    showPage(1);
    expect(enabledButtons()).toEqual(['First page', 'Previous page', 'Next page', 'Last page']);
    showPage(3);
    expect(enabledButtons()).toEqual(['First page', 'Previous page']);
    showPage(0, 1);
    expect(enabledButtons()).toEqual([]);
  });

  it('goes to the page each button stands for', () => {
    showPage(2);

    const pages = Array.from(element.querySelectorAll<HTMLButtonElement>('.page-button'), (button) => {
      button.click();
      return footer.pageIndex();
    });
    expect(pages).toEqual([0, 1, 3, 3]);
  });

  it('offers page sizes, remembers the choice and returns to the first page', () => {
    footer.goToPage(2);
    showPage(2);

    const menu = element.querySelector<HTMLSelectElement>('select[aria-label="Rows per page"]');
    expect([...(menu?.options ?? [])].map((option) => option.value)).toEqual(['10', '25', '50', '100']);
    expect(menu?.value).toBe('25');

    if (menu === null) {
      throw new TypeError('Expected the page size menu.');
    }
    menu.value = '100';
    menu.dispatchEvent(new Event('change'));
    expect(TestBed.inject(PreferencesStoreService).pageSize()).toBe(100);
    expect(footer.pageIndex()).toBe(0);
  });
});
