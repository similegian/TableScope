import { TestBed } from '@angular/core/testing';

import { DatabaseStoreService } from './database-store.service';

const sports = { db_id: 'sports', label: 'Sports' };
const inventory = { db_id: 'inventory', label: 'Inventory' };

function savedId(): string | null {
  return globalThis.localStorage.getItem('tablescope.lastDatabase');
}

describe('DatabaseStoreService', () => {
  let store: DatabaseStoreService;

  beforeEach(() => {
    globalThis.localStorage.clear();
    store = TestBed.inject(DatabaseStoreService);
    store.setDatabases([sports, inventory]);
  });

  it('selects a database and saves it', () => {
    expect(store.selectDatabase('sports')).toBe(true);

    expect(store.activeDatabase()).toEqual(sports);
    expect(savedId()).toBe('"sports"');
  });

  it('accepts any id the server reports', () => {
    const unusual = { db_id: `R&D "west"`, label: 'R&D' };
    store.setDatabases([unusual]);

    expect(store.selectDatabase(unusual.db_id)).toBe(true);
    expect(store.activeDatabase()).toEqual(unusual);
  });

  it('refuses a database that is not in the list and keeps the current one', () => {
    store.selectDatabase('sports');

    expect(store.selectDatabase('missing')).toBe(false);
    expect(store.activeDatabaseId()).toBe('sports');
  });

  it('forgets the active database when a new list does not contain it', () => {
    store.selectDatabase('sports');
    store.setDatabases([sports]);
    expect(store.activeDatabaseId()).toBe('sports');

    store.setDatabases([inventory]);
    expect(store.activeDatabaseId()).toBeNull();
    expect(savedId()).toBeNull();
  });

  it('keeps the active database while it is only unavailable', () => {
    store.selectDatabase('sports');
    const version = store.selectionVersion();

    store.setDatabases([inventory], ['sports']);
    expect([store.activeDatabaseId(), store.activeDatabase(), savedId()]).toEqual(['sports', null, '"sports"']);
    expect(store.isActiveDatabaseUnavailable()).toBe(true);

    store.setDatabases([sports, inventory]);
    expect(store.activeDatabase()).toEqual(sports);
    expect(store.isActiveDatabaseUnavailable()).toBe(false);
    expect(store.selectionVersion()).toBe(version);
  });

  it('forgets the active database when only others are unavailable', () => {
    store.selectDatabase('sports');
    store.setDatabases([], ['inventory']);

    expect(store.activeDatabaseId()).toBeNull();
    expect(store.isActiveDatabaseUnavailable()).toBe(false);
  });

  it('forgets everything when cleared', () => {
    store.selectDatabase('sports');
    store.clearDatabases();

    expect([store.databases(), store.activeDatabaseId(), savedId()]).toEqual([[], null, null]);
  });

  it('counts only real changes of the selection', () => {
    store.selectDatabase('sports');
    const version = store.selectionVersion();
    store.selectDatabase('sports');
    store.selectDatabase('missing');
    expect(store.selectionVersion()).toBe(version);

    store.selectDatabase('inventory');
    expect(store.selectionVersion()).toBe(version + 1);
  });

  it('restores the saved id and checks it once the list is loaded', () => {
    globalThis.localStorage.setItem('tablescope.lastDatabase', '"sports"');
    TestBed.resetTestingModule();
    const restored = TestBed.inject(DatabaseStoreService);

    expect(restored.activeDatabaseId()).toBe('sports');
    expect(restored.activeDatabase()).toBeNull();
    restored.setDatabases([sports]);
    expect(restored.activeDatabase()).toEqual(sports);
  });
});
