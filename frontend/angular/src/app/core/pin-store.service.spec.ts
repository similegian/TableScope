import { TestBed } from '@angular/core/testing';

import { DatabaseStoreService } from './database-store.service';
import { PinStoreService } from './pin-store.service';
import { ServerStoreService } from './server-store.service';

describe('PinStoreService', () => {
  beforeEach(() => {
    globalThis.localStorage.clear();
    globalThis.localStorage.setItem(
      'tablescope.servers',
      JSON.stringify([{ id: 'server-1', name: 'Local', baseUrl: 'http://localhost:3001', description: '' }])
    );
    TestBed.inject(ServerStoreService).selectServer('server-1');
    const databaseStore = TestBed.inject(DatabaseStoreService);
    databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports' }]);
    databaseStore.selectDatabase('sports');
  });

  it('pins and unpins a table and saves it', () => {
    const store = TestBed.inject(PinStoreService);
    store.togglePin('customer');
    store.togglePin('order');
    expect([store.isPinned('customer'), store.isPinned('order'), store.isPinned('invoice')]).toEqual([true, true, false]);

    store.togglePin('customer');
    expect(store.isPinned('customer')).toBe(false);
    expect(globalThis.localStorage.getItem('tablescope.pins')).toBe('{"server-1::sports":["order"]}');
  });

  it('restores saved pins and skips damaged ones', () => {
    globalThis.localStorage.setItem('tablescope.pins', '{"server-1::sports":["customer",5,null]}');
    const store = TestBed.inject(PinStoreService);
    expect(store.isPinned('customer')).toBe(true);

    store.togglePin('order');
    expect(globalThis.localStorage.getItem('tablescope.pins')).toBe('{"server-1::sports":["customer","order"]}');
  });
});
