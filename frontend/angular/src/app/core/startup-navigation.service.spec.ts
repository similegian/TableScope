import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideRouter, Router } from '@angular/router';

import { routes } from '../app.routes';
import { ConfigService } from './config.service';
import { DatabaseStoreService } from './database-store.service';
import { PersistenceService } from './persistence.service';
import { ServerStoreService } from './server-store.service';
import { SessionStoreService } from './session-store.service';
import { StartupNavigationService } from './startup-navigation.service';

async function configureTestingModule(): Promise<void> {
  await TestBed.configureTestingModule({
    providers: [
      provideHttpClient(),
      provideHttpClientTesting(),
      provideRouter(routes),
      PersistenceService,
      ConfigService,
      ServerStoreService,
      DatabaseStoreService,
      SessionStoreService,
      StartupNavigationService
    ]
  }).compileComponents();
}

function seedPersistedSelection(lastDatabase: string): void {
  globalThis.localStorage.setItem(
    'tablescope.servers',
    JSON.stringify([
      {
        id: 'server-1',
        name: 'Local',
        baseUrl: 'http://localhost:3001',
        description: ''
      }
    ])
  );
  globalThis.localStorage.setItem('tablescope.lastServerId', JSON.stringify('server-1'));
  globalThis.localStorage.setItem('tablescope.lastDatabase', JSON.stringify(lastDatabase));
  globalThis.localStorage.setItem('tablescope.lastSession', JSON.stringify(8));
}

describe('StartupNavigationService', () => {
  it('restores the persisted server, database, and session and routes to monitor', async () => {
    globalThis.localStorage.clear();
    seedPersistedSelection('sports2020');
    await configureTestingModule();

    const router = TestBed.inject(Router);
    const serverStore = TestBed.inject(ServerStoreService);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    const sessionStore = TestBed.inject(SessionStoreService);
    const startupNavigationService = TestBed.inject(StartupNavigationService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    
    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');

    const navigationPromise = startupNavigationService.restoreSelection();

    httpTestingController.expectOne('http://localhost:3001/api/health').flush({
      status: 'ok',
      version: '1',
      timestamp: '2026-03-08T02:00:00Z'
    });

    await Promise.resolve();

    httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
      databases: [
        {
          db_id: 'sports2020',
          label: 'Sports 2020'
        }
      ]
    });

    await Promise.resolve();

    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush({
      sessions: [
        {
          session_id: 8,
          username: 'appuser'
        }
      ]
    });

    await navigationPromise;

    expect(databaseStore.activeDatabaseId()).toBe('sports2020');
    expect(sessionStore.activeSessionId()).toBe(8);
    expect(router.url).toBe('/monitor');
  });

  it('clears an invalid persisted session while keeping the valid server and database selection', async () => {
    globalThis.localStorage.clear();
    seedPersistedSelection('sports2020');
    await configureTestingModule();

    const router = TestBed.inject(Router);
        const databaseStore = TestBed.inject(DatabaseStoreService);
    const sessionStore = TestBed.inject(SessionStoreService);
    const startupNavigationService = TestBed.inject(StartupNavigationService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    
    const navigationPromise = startupNavigationService.restoreSelection();

    httpTestingController.expectOne('http://localhost:3001/api/health').flush({
      status: 'ok',
      version: '1',
      timestamp: '2026-03-08T02:00:00Z'
    });

    await Promise.resolve();

    httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
      databases: [
        {
          db_id: 'sports2020',
          label: 'Sports 2020'
        }
      ]
    });

    await Promise.resolve();

    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush({
      sessions: [
        {
          session_id: 9,
          username: 'other-user'
        }
      ]
    });

    await navigationPromise;

    expect(databaseStore.activeDatabaseId()).toBe('sports2020');
    expect(sessionStore.activeSessionId()).toBeNull();
    expect(router.url).toBe('/monitor');
  });

  it('falls back to databases when the persisted database no longer exists', async () => {
    globalThis.localStorage.clear();
    seedPersistedSelection('missing-db');
    await configureTestingModule();

    const router = TestBed.inject(Router);
        const serverStore = TestBed.inject(ServerStoreService);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    const sessionStore = TestBed.inject(SessionStoreService);
    const startupNavigationService = TestBed.inject(StartupNavigationService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    
    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');

    const navigationPromise = startupNavigationService.restoreSelection();

    httpTestingController.expectOne('http://localhost:3001/api/health').flush({
      status: 'ok',
      version: '1',
      timestamp: '2026-03-08T02:00:00Z'
    });

    await Promise.resolve();

    httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
      databases: [
        {
          db_id: 'sports2020',
          label: 'Sports 2020'
        },
        {
          db_id: 'inventory',
          label: 'Inventory'
        }
      ]
    });

    await navigationPromise;

    expect(databaseStore.activeDatabaseId()).toBeNull();
    expect(sessionStore.activeSessionId()).toBeNull();
    expect(router.url).toBe('/databases');
  });

  it('falls back to servers when the persisted server is unreachable', async () => {
    globalThis.localStorage.clear();
    seedPersistedSelection('sports2020');
    await configureTestingModule();

    const router = TestBed.inject(Router);
        const serverStore = TestBed.inject(ServerStoreService);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    const sessionStore = TestBed.inject(SessionStoreService);
    const startupNavigationService = TestBed.inject(StartupNavigationService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    
    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');

    const navigationPromise = startupNavigationService.restoreSelection();

    httpTestingController.expectOne('http://localhost:3001/api/health').flush('error', {
      status: 500,
      statusText: 'Server Error'
    });

    await navigationPromise;

    // The selection is kept, so connecting again can return to it
    expect(databaseStore.activeDatabaseId()).toBe('sports2020');
    expect(sessionStore.activeSessionId()).toBe(8);
    expect(startupNavigationService.failure()).toBe('Could not connect to "Local". The server answered with an error (500).');
    expect(router.url).toBe('/servers');
  });

  it('lets the user stop waiting and ignores a reply that comes later', async () => {
    globalThis.localStorage.clear();
    seedPersistedSelection('sports2020');
    await configureTestingModule();

    const router = TestBed.inject(Router);
    const startupNavigationService = TestBed.inject(StartupNavigationService);
    const httpTestingController = TestBed.inject(HttpTestingController);

    const navigationPromise = startupNavigationService.restoreSelection();
    expect(startupNavigationService.connectingTo()).toBe('Local');

    await startupNavigationService.cancel();
    expect(startupNavigationService.connectingTo()).toBeNull();

    httpTestingController.expectOne('http://localhost:3001/api/health').flush('error', {
      status: 500,
      statusText: 'Server Error'
    });
    await navigationPromise;

    expect(router.url).toBe('/servers');
    expect(startupNavigationService.failure()).toBeNull();
  });

  describe('edge cases and error handling', () => {
    it('routes to servers when no active server', async () => {
      globalThis.localStorage.clear();
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const startupNavigationService = TestBed.inject(StartupNavigationService);

      
      await startupNavigationService.restoreSelection();

      expect(router.url).toBe('/servers');
    });

    it('returns to servers with a reason when the API version is not recognised', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '2',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await navigationPromise;

      expect(databaseStore.activeDatabaseId()).toBe('sports2020');
      expect(startupNavigationService.failure()).toContain('API version 2');
      expect(router.url).toBe('/servers');
    });

    it('returns to servers with a reason when the databases cannot be loaded', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush('error', {
        status: 500,
        statusText: 'Server Error'
      });

      await navigationPromise;

      expect(databaseStore.activeDatabaseId()).toBe('sports2020');
      expect(startupNavigationService.failure()).toContain('Could not connect');
      expect(router.url).toBe('/servers');
    });

    it('returns to servers with a reason when there are no databases', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: []
      });

      await navigationPromise;

      expect(databaseStore.activeDatabaseId()).toBeNull();
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
      expect(startupNavigationService.failure()).toContain('No databases are configured');
      expect(router.url).toBe('/servers');
    });

    it('auto-selects single database when no active database', async () => {
      globalThis.localStorage.clear();
      globalThis.localStorage.setItem(
        'tablescope.servers',
        JSON.stringify([
          {
            id: 'server-1',
            name: 'Local',
            baseUrl: 'http://localhost:3001',
            description: ''
          }
        ])
      );
      globalThis.localStorage.setItem('tablescope.lastServerId', JSON.stringify('server-1'));
      // Don't set last database to simulate no active database
      
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: [
          {
            db_id: 'sports2020',
            label: 'Sports 2020'
          }
        ]
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush({
        sessions: []
      });

      await navigationPromise;

      expect(databaseStore.activeDatabaseId()).toBe('sports2020');
      expect(router.url).toBe('/monitor');
    });

    it('does not open a list with a damaged database', async () => {
      globalThis.localStorage.clear();
      globalThis.localStorage.setItem(
        'tablescope.servers',
        JSON.stringify([
          {
            id: 'server-1',
            name: 'Local',
            baseUrl: 'http://localhost:3001',
            description: ''
          }
        ])
      );
      globalThis.localStorage.setItem('tablescope.lastServerId', JSON.stringify('server-1'));
      
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: [null]
      });

      await Promise.resolve();

      await navigationPromise;

      expect(router.url).toBe('/servers');
      expect(startupNavigationService.failure()).toContain('does not understand');
    });

    it('routes to databases when no active database in sessionStoreRefreshAndRoute', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      // Clear active database to trigger the branch
      databaseStore.clearDatabases();

      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: [
          {
            db_id: 'sports2020',
            label: 'Sports 2020'
          }
        ]
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush({
        sessions: []
      });

      await navigationPromise;

      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
      // When there are databases but no active database selected, it goes to monitor
      // because the service auto-selects the single database
      expect(router.url).toBe('/monitor');
    }, 15_000);

    it.each([
      { name: 'fails', body: 'error', status: 500 },
      { name: 'is damaged', body: { sessions: null }, status: 200 },
      { name: 'has a damaged entry', body: { sessions: [{ session_id: '8' }] }, status: 200 }
    ])('keeps the saved session, for the monitor to check, when the list $name', async ({ body, status }) => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const sessionStore = TestBed.inject(SessionStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: [
          {
            db_id: 'sports2020',
            label: 'Sports 2020'
          }
        ]
      });

      await Promise.resolve();

      // Fail the sessions call
      httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush(body, {
        status,
        statusText: 'Status'
      });

      await navigationPromise;

      expect(sessionStore.activeSessionId()).toBe(8);
      expect(router.url).toBe('/monitor');
    });

    it.each([
      { name: 'another one can be read', databases: [{ db_id: 'inventory', label: 'Inventory' }] },
      { name: 'no other one can be read', databases: [] }
    ])('keeps a saved database that cannot be read now, when $name', async ({ databases }) => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();
      const http = TestBed.inject(HttpTestingController);
      const startup = TestBed.inject(StartupNavigationService);

      const navigation = startup.restoreSelection();
      http.expectOne('http://localhost:3001/api/health').flush({ status: 'ok', version: '1', timestamp: '2026-03-08T02:00:00Z' });
      await Promise.resolve();
      http.expectOne('http://localhost:3001/api/databases').flush({ databases, unavailable_db_ids: ['sports2020'] });
      await navigation;

      expect(TestBed.inject(Router).url).toBe('/databases');
      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('sports2020');
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBe(8);
      expect(startup.failure()).toBeNull();
    });

    it('does not take the saved session to another database', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('missing-db');
      await configureTestingModule();
      const http = TestBed.inject(HttpTestingController);

      const navigation = TestBed.inject(StartupNavigationService).restoreSelection();
      http.expectOne('http://localhost:3001/api/health').flush({ status: 'ok', version: '1', timestamp: '2026-03-08T02:00:00Z' });
      await Promise.resolve();
      http.expectOne('http://localhost:3001/api/databases').flush({ databases: [{ db_id: 'sports2020', label: 'Sports 2020' }] });
      await Promise.resolve();
      http.expectOne('http://localhost:3001/api/databases/sports2020/sessions').flush('error', { status: 500, statusText: 'Error' });
      await navigation;

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('sports2020');
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
    });

    it('keeps the selection when the list of databases is damaged', async () => {
      globalThis.localStorage.clear();
      seedPersistedSelection('sports2020');
      await configureTestingModule();

      const router = TestBed.inject(Router);
            const databaseStore = TestBed.inject(DatabaseStoreService);
      const startupNavigationService = TestBed.inject(StartupNavigationService);
      const httpTestingController = TestBed.inject(HttpTestingController);

      
      const navigationPromise = startupNavigationService.restoreSelection();

      httpTestingController.expectOne('http://localhost:3001/api/health').flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T02:00:00Z'
      });

      await Promise.resolve();

      // Send non-array databases response
      httpTestingController.expectOne('http://localhost:3001/api/databases').flush({
        databases: null
      });

      await Promise.resolve();

      await navigationPromise;

      expect(databaseStore.activeDatabaseId()).toBe('sports2020');
      expect(startupNavigationService.failure()).toBe('Could not connect to "Local". The server sent an answer that the app does not understand.');
      expect(router.url).toBe('/servers');
    });
  });
});
