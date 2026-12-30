import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';

import { ApiService } from './api.service';
import { DatabaseStoreService } from './database-store.service';
import { PersistenceService } from './persistence.service';
import { ServerStoreService } from './server-store.service';
import { StatsService } from './stats.service';
import { SessionStoreService } from './session-store.service';

describe('StatsService', () => {
  beforeEach(async () => {
    globalThis.localStorage.clear();

    await TestBed.configureTestingModule({
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        ApiService,
        PersistenceService,
        ServerStoreService,
        DatabaseStoreService,
        SessionStoreService,
        StatsService
      ]
    }).compileComponents();

    const serverStore = TestBed.inject(ServerStoreService);
    const databaseStore = TestBed.inject(DatabaseStoreService);

    serverStore.addServer({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: ''
    });
    const serverId = serverStore.servers().find(s => s.baseUrl === 'http://localhost:3001')?.id;
    serverStore.selectServer(serverId ?? '');
    databaseStore.setDatabases([
      {
        db_id: 'sports2020',
        label: 'Sports 2020'
      }
    ]);
    databaseStore.selectDatabase('sports2020');
  });

  it('calculates deltas from the reset baseline', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const firstRefreshPromise = service.refresh();
    const firstRequest = httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats');
    firstRequest.flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'customer',
          reads: 10,
          creates: 2,
          updates: 3,
          deletes: 1
        }
      ]
    });
    await firstRefreshPromise;

    service.resetBaseline();

    const secondRefreshPromise = service.refresh();
    const secondRequest = httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats');
    secondRequest.flush({
      timestamp: '2026-03-08T01:00:10Z',
      tables: [
        {
          table_name: 'customer',
          reads: 15,
          creates: 4,
          updates: 2,
          deletes: 1
        }
      ]
    });
    await secondRefreshPromise;

    expect(service.rows()).toEqual([
      {
        table_name: 'customer',
        reads: 5,
        creates: 2,
        updates: 0,
        deletes: 0,
        total: 7
      }
    ]);
  });

  it('clamps negative deltas to zero for reset baselines', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const firstRefreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'customer',
          reads: 12,
          creates: 4,
          updates: 3,
          deletes: 2
        }
      ]
    });
    await firstRefreshPromise;

    service.resetBaseline();

    const secondRefreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:05Z',
      tables: [
        {
          table_name: 'customer',
          reads: 2,
          creates: 1,
          updates: 3,
          deletes: 0
        }
      ]
    });
    await secondRefreshPromise;

    expect(service.rows()[0]).toEqual({
      table_name: 'customer',
      reads: 0,
      creates: 0,
      updates: 0,
      deletes: 0,
      total: 0
    });
  });

  it('uses the previous snapshot for the since_last_refresh comparison window', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const firstRefreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'customer',
          reads: 10,
          creates: 0,
          updates: 0,
          deletes: 0
        }
      ]
    });
    await firstRefreshPromise;

    const secondRefreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:05Z',
      tables: [
        {
          table_name: 'customer',
          reads: 13,
          creates: 1,
          updates: 0,
          deletes: 0
        }
      ]
    });
    await secondRefreshPromise;

    service.setComparisonWindow('since_last_refresh');

    expect(service.rows()).toEqual([
      {
        table_name: 'customer',
        reads: 3,
        creates: 1,
        updates: 0,
        deletes: 0,
        total: 4
      }
    ]);
  });

  it('marks data as stale when refresh fails and preserves last rows', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const firstRefreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'customer',
          reads: 8,
          creates: 1,
          updates: 0,
          deletes: 0
        }
      ]
    });
    await firstRefreshPromise;

    const refreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush('error', {
      status: 500,
      statusText: 'Server Error'
    });
    await refreshPromise;

    expect(service.isStale()).toBe(true);
    expect(service.rows()).toEqual([
      {
        table_name: 'customer',
        reads: 8,
        creates: 1,
        updates: 0,
        deletes: 0,
        total: 9
      }
    ]);
  });

  it('logs server error details for non-2xx refresh responses', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const consoleErrorSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

    try {
      const refreshPromise = service.refresh();
      httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush(
        { error: 'Backend exploded' },
        {
          status: 500,
          statusText: 'Server Error'
        }
      );
      await refreshPromise;

      expect(consoleErrorSpy).toHaveBeenCalledWith(
        'Stats refresh request failed.',
        expect.objectContaining({
          status: 500,
          error: 'Backend exploded'
        })
      );
      expect(service.isStale()).toBe(true);
      expect(service.errorMessage()).toContain('Could not refresh table activity data.');
    } finally {
      consoleErrorSpy.mockRestore();
    }
  });

  it('treats missing tables as a failed refresh', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const consoleErrorSpy = vi.spyOn(console, 'error').mockImplementation(() => {});

    try {
      const refreshPromise = service.refresh();
      httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
        timestamp: '2026-03-08T01:00:00Z'
      });
      await refreshPromise;

      expect(consoleErrorSpy).toHaveBeenCalledWith('Stats refresh response was malformed.', expect.any(TypeError));
      expect(service.isStale()).toBe(true);
      expect(service.errorMessage()).toContain('Could not refresh table activity data.');
    } finally {
      consoleErrorSpy.mockRestore();
    }
  });

  it.each([
    ['a missing counter', { reads: undefined }],
    ['a counter sent as text', { reads: '500' }],
    ['a negative counter', { deletes: -1 }],
    ['a missing table name', { table_name: undefined }]
  ])('treats %s as a failed refresh and keeps the last data', async (_name, change) => {
    const log = vi.spyOn(console, 'error').mockImplementation(() => {});
    const service = TestBed.inject(StatsService);
    const http = TestBed.inject(HttpTestingController);
    const url = 'http://localhost:3001/api/databases/sports2020/stats';
    const customer = { table_name: 'customer', reads: 10, creates: 0, updates: 0, deletes: 0 };
    const loaded = service.refresh();
    http.expectOne(url).flush({ timestamp: 'first', tables: [customer] });
    await loaded;

    const refresh = service.refresh();
    http.expectOne(url).flush({ timestamp: 'second', tables: [customer, { ...customer, table_name: 'order', ...change }] });
    await refresh;

    expect(log).toHaveBeenCalledWith('Stats refresh response was malformed.', expect.any(TypeError));
    expect([service.isStale(), service.errorMessage(), service.lastSuccessfulRefreshAt()])
      .toEqual([true, 'Could not refresh table activity data. The server sent an answer that the app does not understand.', 'first']);
    expect(service.rows()).toEqual([{ ...customer, total: 10 }]);
  });

  it.each([undefined, null, ''])('treats the timestamp %s as a failed refresh', async (timestamp) => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const service = TestBed.inject(StatsService);
    const refresh = service.refresh();
    TestBed.inject(HttpTestingController).expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp,
      tables: [{ table_name: 'customer', reads: 10, creates: 0, updates: 0, deletes: 0 }]
    });
    await refresh;

    expect([service.isStale(), service.rows(), service.lastSuccessfulRefreshAt()]).toEqual([true, [], null]);
  });

  it('treats an empty reply as a failed refresh', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const service = TestBed.inject(StatsService);
    const refresh = service.refresh();
    TestBed.inject(HttpTestingController).expectOne('http://localhost:3001/api/databases/sports2020/stats').flush(null);
    await refresh;

    expect([service.loading(), service.isStale()]).toEqual([false, true]);
  });

  it('appends the selected session id to stats requests', async () => {
    const service = TestBed.inject(StatsService);
    const sessionStore = TestBed.inject(SessionStoreService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    sessionStore.setSessions([
      {
        session_id: 8,
        username: 'appuser'
      }
    ]);
    sessionStore.selectSession(8);

    const refreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats?session_id=8').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: []
    });
    await refreshPromise;

    expect(service.isStale()).toBe(false);
  });

  it('cancels a refresh when a new one starts', async () => {
    const service = TestBed.inject(StatsService);
    const http = TestBed.inject(HttpTestingController);
    const url = 'http://localhost:3001/api/databases/sports2020/stats';

    const first = service.refresh();
    const firstRequest = http.expectOne(url);
    const second = service.refresh();
    expect(firstRequest.cancelled).toBe(true);
    await first;
    expect(service.loading()).toBe(true);

    http.expectOne((request) => request.url === url).flush({
      timestamp: 'second',
      tables: [{ table_name: 'customer', reads: 20, creates: 0, updates: 0, deletes: 0 }]
    });
    await second;

    expect(service.rows()).toEqual([expect.objectContaining({ table_name: 'customer', reads: 20 })]);
    expect([service.lastSuccessfulRefreshAt(), service.loading(), service.isStale(), service.errorMessage()])
      .toEqual(['second', false, false, null]);
  });

  it.each([
    ['server address', (): void => {
      const store = TestBed.inject(ServerStoreService);
      const id = store.activeServerId() ?? '';
      store.updateServer(id, { name: 'Moved', baseUrl: 'http://localhost:4001', description: '' });
    }],
    ['database', (): void => {
      TestBed.inject(DatabaseStoreService).clearDatabases();
    }],
    ['session', (): void => {
      const store = TestBed.inject(SessionStoreService);
      store.setSessions([{ session_id: 1, username: 'app' }]);
      store.selectSession(1);
    }]
  ])('clears the data and cancels the refresh when the %s changes', async (_name, change) => {
    const service = TestBed.inject(StatsService);
    const http = TestBed.inject(HttpTestingController);
    const url = 'http://localhost:3001/api/databases/sports2020/stats';
    const loaded = service.refresh();
    http.expectOne(url).flush({
      timestamp: 'first',
      tables: [{ table_name: 'customer', reads: 10, creates: 0, updates: 0, deletes: 0 }]
    });
    await loaded;
    expect(service.rows()).toHaveLength(1);
    const cancelled = service.refresh();
    const request = http.expectOne(url);

    change();
    TestBed.tick();
    await cancelled;

    expect(request.cancelled).toBe(true);
    expect([service.rows(), service.lastSuccessfulRefreshAt(), service.loading(), service.isStale(), service.errorMessage()])
      .toEqual([[], null, false, false, null]);
  });

  it('uses the since_database_start comparison window', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const refreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'customer',
          reads: 10,
          creates: 2,
          updates: 3,
          deletes: 1
        }
      ]
    });
    await refreshPromise;

    service.setComparisonWindow('since_database_start');

    expect(service.rows()).toEqual([
      {
        table_name: 'customer',
        reads: 10,
        creates: 2,
        updates: 3,
        deletes: 1,
        total: 16
      }
    ]);
  });

  it('returns error when no server or database selected', async () => {
    const service = TestBed.inject(StatsService);
    const serverStore = TestBed.inject(ServerStoreService);

    // Clear server selection by removing the active server (since selectServer no longer accepts null)
    const activeServer = serverStore.activeServer();
    if (activeServer) {
      serverStore.removeServer(activeServer.id);
    }

    const refreshPromise = service.refresh();
    await refreshPromise;

    expect(service.errorMessage()).toBe('Select a server and database before loading monitor data.');
    expect(service.loading()).toBe(false);
    expect(service.rows()).toEqual([]);
  });

  it('sorts tables by name when totals are equal', async () => {
    const service = TestBed.inject(StatsService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const refreshPromise = service.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2026-03-08T01:00:00Z',
      tables: [
        {
          table_name: 'zebra',
          reads: 5,
          creates: 0,
          updates: 0,
          deletes: 0
        },
        {
          table_name: 'alpha',
          reads: 3,
          creates: 2,
          updates: 0,
          deletes: 0
        },
        {
          table_name: 'beta',
          reads: 5,
          creates: 0,
          updates: 0,
          deletes: 0
        }
      ]
    });
    await refreshPromise;

    // alpha and beta both have total 5, should be sorted alphabetically
    // zebra has total 5, should be first alphabetically among equals
    expect(service.rows()).toEqual([
      {
        table_name: 'alpha',
        reads: 3,
        creates: 2,
        updates: 0,
        deletes: 0,
        total: 5
      },
      {
        table_name: 'beta',
        reads: 5,
        creates: 0,
        updates: 0,
        deletes: 0,
        total: 5
      },
      {
        table_name: 'zebra',
        reads: 5,
        creates: 0,
        updates: 0,
        deletes: 0,
        total: 5
      }
    ]);
  });

});
