import { TestBed } from '@angular/core/testing';

import { databaseScopedSignal } from './database-scoped-signal.utility';
import { DatabaseStoreService } from './database-store.service';
import type { PersistedSignal } from './persisted-signal.utility';
import { ServerStoreService } from './server-store.service';

const KEY = 'tablescope.example';
const EMPTY = 'nothing';

function save(value: unknown): void {
  globalThis.localStorage.setItem(KEY, JSON.stringify(value));
}

function saved(): unknown {
  return JSON.parse(globalThis.localStorage.getItem(KEY) ?? 'null');
}

function createSignal(): PersistedSignal<string> {
  return TestBed.runInInjectionContext(() =>
    databaseScopedSignal(KEY, (stored) => (typeof stored === 'string' ? stored : EMPTY), EMPTY)
  );
}

function select(serverId: string, databaseId: string): void {
  TestBed.inject(ServerStoreService).selectServer(serverId);
  TestBed.inject(DatabaseStoreService).selectDatabase(databaseId);
}

describe('databaseScopedSignal', () => {
  beforeEach(() => {
    globalThis.localStorage.clear();
    globalThis.localStorage.setItem('tablescope.servers', JSON.stringify([
      { id: 'a', name: 'A', baseUrl: 'http://a:3001', description: '' },
      { id: 'b', name: 'B', baseUrl: 'http://b:3001', description: '' }
    ]));
    TestBed.inject(DatabaseStoreService).setDatabases([
      { db_id: 'sports', label: 'Sports' },
      { db_id: 'my stock', label: 'Stock' }
    ]);
    select('a', 'sports');
  });

  it('keeps a separate value for every server and database', () => {
    const example = createSignal();
    example.set('a sports');
    select('a', 'my stock');
    expect(example.value()).toBe(EMPTY);
    example.set('a stock');
    select('b', 'sports');
    expect(example.value()).toBe(EMPTY);
    example.set('b sports');

    select('a', 'sports');
    expect(example.value()).toBe('a sports');
    expect(saved()).toEqual({ 'a::sports': 'a sports', 'a::my stock': 'a stock', 'b::sports': 'b sports' });
  });

  it('restores saved values, also for a database with a space in its id', () => {
    save({ 'a::sports': 'one', 'a::my stock': 'two' });
    const example = createSignal();

    expect(example.value()).toBe('one');
    select('a', 'my stock');
    expect(example.value()).toBe('two');
  });

  it.each([null, 'text', 5, ['x'], { 'a::sports': 5 }])('starts empty when the saved data is damaged: %j', (damaged) => {
    save(damaged);
    const example = createSignal();

    expect(example.value()).toBe(EMPTY);
    example.set('works');
    expect(saved()).toEqual({ 'a::sports': 'works' });
  });

  it('is not misled by a saved key that names a built-in property', () => {
    globalThis.localStorage.setItem(KEY, '{"__proto__":{"a::sports":"wrong"},"constructor":"wrong"}');
    const example = createSignal();

    expect(example.value()).toBe(EMPTY);
    example.set('right');
    expect(example.value()).toBe('right');
    expect(({} as Record<string, unknown>)['a::sports']).toBeUndefined();
  });

  it('keeps what another tab saved for other databases', () => {
    const example = createSignal();
    save({ 'b::sports': 'other tab' });
    example.set('this tab');

    expect(saved()).toEqual({ 'a::sports': 'this tab', 'b::sports': 'other tab' });
  });

  it('is empty and ignores changes without an active database', () => {
    TestBed.inject(DatabaseStoreService).clearDatabases();
    const example = createSignal();
    example.set('ignored');

    expect(example.value()).toBe(EMPTY);
    expect(saved()).toBeNull();
  });
});
