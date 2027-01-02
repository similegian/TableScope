import { TestBed } from '@angular/core/testing';

import { PreferencesStoreService } from './preferences-store.service';

const DEFAULTS = {
  themeMode: 'light',
  comparisonWindow: 'since_reset',
  hideInactive: false,
  indexActivity: false,
  pageSize: 50,
  autoRefreshIntervalSeconds: 0
};
const CHANGED = {
  themeMode: 'dark',
  comparisonWindow: 'since_database_start',
  hideInactive: true,
  indexActivity: true,
  pageSize: 25,
  autoRefreshIntervalSeconds: 10
};

function values(store: PreferencesStoreService): unknown {
  return {
    themeMode: store.themeMode(),
    comparisonWindow: store.comparisonWindow(),
    hideInactive: store.hideInactive(),
    indexActivity: store.indexActivity(),
    pageSize: store.pageSize(),
    autoRefreshIntervalSeconds: store.autoRefreshIntervalSeconds()
  };
}

function save(preferences: unknown): void {
  globalThis.localStorage.setItem('tablescope.prefs', JSON.stringify(preferences));
}

describe('PreferencesStoreService', () => {
  beforeEach(() => {
    globalThis.localStorage.clear();
    globalThis.document.body.className = '';
    globalThis.document.body.style.colorScheme = '';
  });

  it('starts with the defaults', () => {
    expect(values(TestBed.inject(PreferencesStoreService))).toEqual(DEFAULTS);
  });

  it('restores saved preferences', () => {
    save(CHANGED);
    expect(values(TestBed.inject(PreferencesStoreService))).toEqual(CHANGED);
  });

  it.each([
    'text',
    { themeMode: 'blue', comparisonWindow: 'x', hideInactive: 'yes', pageSize: 2.5, autoRefreshIntervalSeconds: 7 },
    { pageSize: 0 }
  ])('replaces damaged values with the defaults: %j', (damaged) => {
    save(damaged);
    expect(values(TestBed.inject(PreferencesStoreService))).toEqual(DEFAULTS);
  });

  it('saves every change', () => {
    const store = TestBed.inject(PreferencesStoreService);
    store.toggleTheme();
    store.setComparisonWindow('since_database_start');
    store.setHideInactive(true);
    store.setIndexActivity(true);
    store.setPageSize(25);
    store.setAutoRefreshIntervalSeconds(10);

    expect(values(store)).toEqual(CHANGED);
    expect(JSON.parse(globalThis.localStorage.getItem('tablescope.prefs') ?? '')).toEqual(CHANGED);
  });

  it('applies the theme to the page', () => {
    save(CHANGED);
    const store = TestBed.inject(PreferencesStoreService);
    const { body } = globalThis.document;
    TestBed.tick();
    expect([body.className, body.style.colorScheme]).toEqual(['theme-dark', 'dark']);

    store.toggleTheme();
    TestBed.tick();
    expect([body.className, body.style.colorScheme]).toEqual(['theme-light', 'light']);
  });
});
