import { TestBed } from '@angular/core/testing';

import { DatabaseStoreService } from './database-store.service';
import { PersistenceService } from './persistence.service';
import { PinStoreService } from './pin-store.service';
import { PreferencesStoreService } from './preferences-store.service';
import { ServerStoreService } from './server-store.service';
import { SessionStoreService } from './session-store.service';
import { ThresholdStoreService } from './threshold-store.service';

function failToSave(): never {
  throw new DOMException('Storage is full', 'QuotaExceededError');
}

describe('stores working together', () => {
  const serverDraft = { name: 'Local', baseUrl: 'http://localhost:3001', description: '' };

  function selectServerAndDatabase(): string {
    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.addServer(serverDraft);
    const serverId = serverStore.servers()[0]?.id ?? '';
    serverStore.selectServer(serverId);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports' }]);
    databaseStore.selectDatabase('sports');
    return serverId;
  }

  beforeEach(() => {
    globalThis.localStorage.clear();
  });

  it('applies every change when the browser cannot save, and warns until dismissed', () => {
    const setItem = vi.spyOn(Storage.prototype, 'setItem').mockImplementation(failToSave);
    const removeItem = vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(failToSave);

    try {
      const persistence = TestBed.inject(PersistenceService);
      const serverStore = TestBed.inject(ServerStoreService);
      const databaseStore = TestBed.inject(DatabaseStoreService);
      const sessionStore = TestBed.inject(SessionStoreService);
      const pinStore = TestBed.inject(PinStoreService);
      const thresholdStore = TestBed.inject(ThresholdStoreService);
      const preferencesStore = TestBed.inject(PreferencesStoreService);
      expect(persistence.showSaveWarning()).toBe(false);

      const serverId = selectServerAndDatabase();
      expect(persistence.showSaveWarning()).toBe(true);
      expect(databaseStore.activeDatabaseId()).toBe('sports');
      serverStore.updateServer(serverId, { ...serverDraft, name: 'Renamed' });
      expect(serverStore.activeServer()?.name).toBe('Renamed');

      sessionStore.setSessions([{ session_id: 1, username: 'user' }]);
      sessionStore.selectSession(1);
      expect(sessionStore.activeSessionId()).toBe(1);
      sessionStore.selectSession(null);
      expect(sessionStore.activeSessionId()).toBeNull();

      pinStore.togglePin('customer');
      expect(pinStore.isPinned('customer')).toBe(true);
      thresholdStore.upsertRule({ metric: 'reads', severity: 'warning', limit: 10 });
      expect(thresholdStore.rules()).toHaveLength(1);

      preferencesStore.toggleTheme();
      preferencesStore.setPageSize(100);
      preferencesStore.setHideInactive(true);
      preferencesStore.setComparisonWindow('since_last_refresh');
      preferencesStore.setAutoRefreshIntervalSeconds(5);
      expect([
        preferencesStore.themeMode(), preferencesStore.pageSize(), preferencesStore.hideInactive(),
        preferencesStore.comparisonWindow(), preferencesStore.autoRefreshIntervalSeconds()
      ]).toEqual(['dark', 100, true, 'since_last_refresh', 5]);

      persistence.dismissSaveWarning();
      serverStore.removeServer(serverId);
      databaseStore.clearDatabases();
      expect([serverStore.servers(), serverStore.activeServerId(), databaseStore.activeDatabaseId()]).toEqual([[], null, null]);
      expect(persistence.showSaveWarning()).toBe(false);
    } finally {
      setItem.mockRestore();
      removeItem.mockRestore();
    }
  });

  it('does not select what another tab saved when the lists are loaded again', () => {
    selectServerAndDatabase();
    const sessionStore = TestBed.inject(SessionStoreService);
    const sessions = [{ session_id: 5, username: 'user' }];
    sessionStore.setSessions(sessions);
    globalThis.localStorage.setItem('tablescope.lastSession', '5');

    sessionStore.setSessions(sessions);

    expect(sessionStore.activeSessionId()).toBeNull();
  });

  it('keeps pins and thresholds when the server URL changes', () => {
    const serverId = selectServerAndDatabase();
    TestBed.inject(PinStoreService).togglePin('customer');
    TestBed.inject(ThresholdStoreService).upsertRule({ metric: 'reads', severity: 'warning', limit: 10 });

    TestBed.inject(ServerStoreService).updateServer(serverId, { ...serverDraft, baseUrl: 'http://localhost:4001' });

    expect(TestBed.inject(PinStoreService).isPinned('customer')).toBe(true);
    expect(TestBed.inject(ThresholdStoreService).rules()).toHaveLength(1);
  });

  it('skips saved servers that are damaged', () => {
    globalThis.localStorage.setItem(
      'tablescope.servers',
      JSON.stringify([null, { id: 'broken' }, { id: 'server-1', ...serverDraft }])
    );

    expect(TestBed.inject(ServerStoreService).servers()).toEqual([{ id: 'server-1', ...serverDraft }]);
  });
});
