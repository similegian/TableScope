import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { Router, provideRouter } from '@angular/router';
import type { MockInstance } from 'vitest';

import { routes } from '../../app.routes';
import { DatabaseStoreService } from '../../core/database-store.service';
import { PersistenceService } from '../../core/persistence.service';
import { ServerStoreService } from '../../core/server-store.service';
import { SessionStoreService } from '../../core/session-store.service';
import { StatsService } from '../../core/stats.service';
import { DatabaseSelectorPageComponent } from './database-selector-page.component';

function clickDatabase(element: HTMLElement, index: number): void {
  const button = element.querySelectorAll<HTMLButtonElement>('button.database-card')[index];
  if (button === undefined) {
    throw new TypeError(`Expected database button ${String(index)} to be rendered.`);
  }
  button.click();
}

function clickTryAgain(element: HTMLElement): void {
  element.querySelector<HTMLButtonElement>('button.button-primary')?.click();
}

describe('DatabaseSelectorPageComponent', () => {
  beforeEach(async () => {
    globalThis.localStorage.clear();

    await TestBed.configureTestingModule({
      imports: [DatabaseSelectorPageComponent],
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        provideRouter(routes),
        PersistenceService,
        ServerStoreService,
        DatabaseStoreService,
        SessionStoreService
      ]
    }).compileComponents();

    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.addServer({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: ''
    });
    const serverId = serverStore.servers().find(s => s.baseUrl === 'http://localhost:3001')?.id;
    serverStore.selectServer(serverId ?? '');
  });

  it('auto-selects the only available database', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const databaseStore = TestBed.inject(DatabaseStoreService);

    fixture.detectChanges();

    const request = httpTestingController.expectOne('http://localhost:3001/api/databases');
    request.flush({
      databases: [
        {
          db_id: 'sports2020',
          label: 'Sports 2020'
        }
      ]
    });

    await fixture.whenStable();

    expect(databaseStore.activeDatabaseId()).toBe('sports2020');
  });

  it('shows an empty-database error and waits for explicit back action', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const router = TestBed.inject(Router);
    const navigateByUrlSpy = vi.spyOn(router, 'navigateByUrl');

    fixture.detectChanges();

    const request = httpTestingController.expectOne('http://localhost:3001/api/databases');
    request.flush({
      databases: []
    });

    await fixture.whenStable();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.textContent).toContain('No databases are configured for this server. Choose a different server.');
    expect(navigateByUrlSpy).not.toHaveBeenCalledWith('/servers');

    const backButton = compiled.querySelector<HTMLButtonElement>('button.button-secondary');
    if (!(backButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected back button to be rendered for empty database state.');
    }

    backButton.click();
    await fixture.whenStable();

    expect(navigateByUrlSpy).toHaveBeenCalledWith('/servers');
  });

  it('renders the database list when multiple databases are returned', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);

    fixture.detectChanges();

    const request = httpTestingController.expectOne('http://localhost:3001/api/databases');
    request.flush({
      databases: [
        {
          db_id: 'sports2020',
          label: 'Sports 2020',
          host: 'db-01',
          platform: 'OpenEdge'
        },
        {
          db_id: 'inventory',
          label: 'Inventory'
        }
      ]
    });

    await fixture.whenStable();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;

    expect(compiled.textContent).toContain('Sports 2020');
    expect(compiled.textContent).toContain('Inventory');
  });

  it('redirects to server selector when no active server is set', async () => {
    // Mock activeServer to return null
    const serverStore = TestBed.inject(ServerStoreService);
    vi.spyOn(serverStore, 'activeServer').mockReturnValue(null);

    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const router = TestBed.inject(Router);
    const navigateByUrlSpy = vi.spyOn(router, 'navigateByUrl');

    fixture.detectChanges();
    await fixture.whenStable();

    expect(navigateByUrlSpy).toHaveBeenCalledWith('/servers');
  });

  it('handles database selection with session loading', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const router = TestBed.inject(Router);
    const navigateSpy = vi.spyOn(router, 'navigateByUrl');

    fixture.detectChanges();

    // Mock databases response with MULTIPLE databases to prevent auto-selection
    const databasesRequest = httpTestingController.expectOne('http://localhost:3001/api/databases');
    databasesRequest.flush({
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

    await fixture.whenStable();
    fixture.detectChanges();

    // Verify the database list is rendered
    const compiled = fixture.nativeElement as HTMLElement;
    const databaseButtons = compiled.querySelectorAll('button.database-card');
    expect(databaseButtons.length).toBe(2);
    
    // Click the first database button (sports2020)
    (databaseButtons[0] as HTMLButtonElement).click();

    // Expect the sessions request
    const sessionsRequest = httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions');
    sessionsRequest.flush({
      sessions: [
        {
          session_id: 1,
          name: 'Test Session',
          username: 'testuser'
        }
      ]
    });

    // Don't wait for navigation - just verify the request was made and sessions loaded
    const sessionStore = TestBed.inject(SessionStoreService);
    // Use a small delay to allow the session store to update
    await new Promise(resolve => setTimeout(resolve, 0));
    expect(sessionStore.sessions()).toHaveLength(1);
    expect(sessionStore.sessions()[0]?.session_id).toBe(1);

    // Verify navigation was called
    expect(navigateSpy).toHaveBeenCalledWith('/monitor');
  });

  it('handles database selection with session loading error', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const router = TestBed.inject(Router);
    const navigateSpy = vi.spyOn(router, 'navigateByUrl');

    fixture.detectChanges();

    // Mock databases response with MULTIPLE databases to prevent auto-selection
    const databasesRequest = httpTestingController.expectOne('http://localhost:3001/api/databases');
    databasesRequest.flush({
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

    await fixture.whenStable();
    fixture.detectChanges();

    // Verify the database list is rendered
    const compiled = fixture.nativeElement as HTMLElement;
    const databaseButtons = compiled.querySelectorAll('button.database-card');
    expect(databaseButtons.length).toBe(2);
    
    // Click the first database button (sports2020)
    (databaseButtons[0] as HTMLButtonElement).click();

    // Expect the sessions request and mock error
    const sessionsRequest = httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/sessions');
    sessionsRequest.error(new ProgressEvent('Network error'));

    // Don't wait for navigation - just verify the request was made and sessions cleared
    const sessionStore = TestBed.inject(SessionStoreService);
    // Use a small delay to allow the session store to update
    await new Promise(resolve => setTimeout(resolve, 0));
    expect(sessionStore.sessions()).toHaveLength(0);

    // Verify navigation was called
    expect(navigateSpy).toHaveBeenCalledWith('/monitor');
  });

  it('handles API error when loading databases', async () => {
    const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);

    fixture.detectChanges();

    const request = httpTestingController.expectOne('http://localhost:3001/api/databases');
    request.error(new ProgressEvent('Network error'));

    await fixture.whenStable();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.textContent).toContain('Failed to load databases from the server');
  });

  describe('when the user moves on or a request fails', () => {
    const databasesUrl = 'http://localhost:3001/api/databases';
    const databases = [
      { db_id: 'sports2020', label: 'Sports 2020' },
      { db_id: 'inventory', label: 'Inventory' }
    ];

    it('ignores a database list that arrives after the page was closed', async () => {
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      fixture.detectChanges();
      const request = TestBed.inject(HttpTestingController).expectOne(databasesUrl);

      fixture.destroy();
      request.flush({ databases: databases.slice(0, 1) });
      await new Promise((resolve) => setTimeout(resolve, 0));

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBeNull();
      expect(navigateSpy).not.toHaveBeenCalled();
    });

    it('does not open the monitor when sessions arrive after the page was closed', async () => {
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      const http = TestBed.inject(HttpTestingController);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases });
      await fixture.whenStable();
      fixture.detectChanges();
      clickDatabase(fixture.nativeElement as HTMLElement, 0);

      fixture.destroy();
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [{ session_id: 1, username: 'old' }] });
      await new Promise((resolve) => setTimeout(resolve, 0));

      expect(TestBed.inject(SessionStoreService).sessions()).toEqual([]);
      expect(navigateSpy).not.toHaveBeenCalled();
    });

    it('uses the last database chosen when an earlier choice answers later', async () => {
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      const http = TestBed.inject(HttpTestingController);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases });
      await fixture.whenStable();
      fixture.detectChanges();
      clickDatabase(fixture.nativeElement as HTMLElement, 0);
      clickDatabase(fixture.nativeElement as HTMLElement, 1);

      http.expectOne(`${databasesUrl}/inventory/sessions`).flush({ sessions: [{ session_id: 2, username: 'new' }] });
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [{ session_id: 1, username: 'old' }] });
      await new Promise((resolve) => setTimeout(resolve, 0));

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('inventory');
      expect(TestBed.inject(SessionStoreService).sessions()).toEqual([{ session_id: 2, username: 'new' }]);
      expect(navigateSpy).toHaveBeenCalledTimes(1);
    });

    it('keeps the current database and session when the list cannot be loaded', async () => {
      const databaseStore = TestBed.inject(DatabaseStoreService);
      const sessionStore = TestBed.inject(SessionStoreService);
      databaseStore.setDatabases(databases);
      databaseStore.selectDatabase('inventory');
      sessionStore.setSessions([{ session_id: 1, username: 'user' }]);
      sessionStore.selectSession(1);
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();

      TestBed.inject(HttpTestingController).expectOne(databasesUrl).error(new ProgressEvent('Network error'));
      await fixture.whenStable();

      expect(databaseStore.activeDatabase()?.db_id).toBe('inventory');
      expect(sessionStore.activeSessionId()).toBe(1);
      expect(TestBed.inject(PersistenceService).read('tablescope.lastDatabase')).toBe('inventory');
    });

    it.each([
      { name: 'chosen again', available: databases },
      { name: 'the only one and opens by itself', available: databases.slice(1) }
    ])('keeps the session and baselines when the current database is $name', async ({ available }) => {
      const databaseStore = TestBed.inject(DatabaseStoreService);
      const sessionStore = TestBed.inject(SessionStoreService);
      const statsService = TestBed.inject(StatsService);
      const http = TestBed.inject(HttpTestingController);
      databaseStore.setDatabases(databases);
      databaseStore.selectDatabase('inventory');
      sessionStore.setSessions([{ session_id: 1, username: 'user' }]);
      sessionStore.selectSession(1);
      const refresh = statsService.refresh();
      http.expectOne(`${databasesUrl}/inventory/stats?session_id=1`).flush({
        timestamp: '2026-03-08T01:00:00Z',
        tables: [{ table_name: 'item', reads: 5, creates: 0, updates: 0, deletes: 0 }]
      });
      await refresh;
      statsService.resetBaseline();
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases: available });
      await fixture.whenStable();
      fixture.detectChanges();

      if (available.length > 1) {
        clickDatabase(fixture.nativeElement as HTMLElement, 1);
        await fixture.whenStable();
      }

      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
      expect(sessionStore.activeSessionId()).toBe(1);
      expect(statsService.rows()).toEqual([expect.objectContaining({ table_name: 'item', reads: 0 })]);
    });

    it('checks a saved session before opening the current database after a failed start', async () => {
      const persistence = TestBed.inject(PersistenceService);
      persistence.write('tablescope.lastDatabase', 'inventory');
      persistence.write('tablescope.lastSession', 1);
      const sessionStore = TestBed.inject(SessionStoreService);
      const http = TestBed.inject(HttpTestingController);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases });
      await fixture.whenStable();
      fixture.detectChanges();
      expect(sessionStore.activeSessionId()).toBe(1);

      clickDatabase(fixture.nativeElement as HTMLElement, 1);
      http.expectOne(`${databasesUrl}/inventory/sessions`).error(new ProgressEvent('Network error'));
      await new Promise((resolve) => setTimeout(resolve, 0));

      // The monitor checks it again before it shows its activity
      expect(sessionStore.activeSessionId()).toBe(1);
      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
    });

    it('explains when the monitor cannot be opened for the only database', async () => {
      const http = TestBed.inject(HttpTestingController);
      vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockRejectedValue(new Error('Failed to load chunk'));
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases: databases.slice(0, 1) });
      await new Promise((resolve) => setTimeout(resolve, 0));
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [] });
      await new Promise((resolve) => setTimeout(resolve, 0));
      fixture.detectChanges();

      expect((fixture.nativeElement as HTMLElement).textContent).toContain('Could not open the monitor');
      // It asks for a reload instead
      expect((fixture.nativeElement as HTMLElement).querySelector('button.button-primary')).toBeNull();
    });

    it('still opens a database when a later choice is rejected', async () => {
      const http = TestBed.inject(HttpTestingController);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases });
      await fixture.whenStable();
      fixture.detectChanges();

      clickDatabase(fixture.nativeElement as HTMLElement, 0);
      vi.spyOn(TestBed.inject(DatabaseStoreService), 'selectDatabase').mockReturnValue(false);
      clickDatabase(fixture.nativeElement as HTMLElement, 1);
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [] });
      await new Promise((resolve) => setTimeout(resolve, 0));

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('sports2020');
      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
    });

    it('stays on the page when the chosen database is rejected', async () => {
      const databaseStore = TestBed.inject(DatabaseStoreService);
      databaseStore.setDatabases(databases);
      databaseStore.selectDatabase('inventory');
      const http = TestBed.inject(HttpTestingController);
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      fixture.detectChanges();
      http.expectOne(databasesUrl).flush({ databases });
      await fixture.whenStable();
      fixture.detectChanges();
      vi.spyOn(TestBed.inject(DatabaseStoreService), 'selectDatabase').mockReturnValue(false);

      clickDatabase(fixture.nativeElement as HTMLElement, 0);
      await fixture.whenStable();

      http.expectNone(`${databasesUrl}/sports2020/sessions`);
      expect(databaseStore.activeDatabaseId()).toBe('inventory');
      expect(navigateSpy).not.toHaveBeenCalled();
    });
  });

  describe('when databases cannot be read now', () => {
    const databasesUrl = 'http://localhost:3001/api/databases';
    const sports = { db_id: 'sports2020', label: 'Sports 2020' };
    const inventory = { db_id: 'inventory', label: 'Inventory' };
    let navigateSpy: MockInstance<Router['navigateByUrl']>;

    async function openPage(answer: object): Promise<{ page: HTMLElement; update: () => Promise<void> }> {
      const fixture = TestBed.createComponent(DatabaseSelectorPageComponent);
      const update = async (): Promise<void> => {
        await new Promise((resolve) => setTimeout(resolve, 0));
        fixture.detectChanges();
      };
      fixture.detectChanges();
      TestBed.inject(HttpTestingController).expectOne(databasesUrl).flush(answer);
      await update();
      return { page: fixture.nativeElement as HTMLElement, update };
    }

    beforeEach(() => {
      const persistence = TestBed.inject(PersistenceService);
      persistence.write('tablescope.lastDatabase', 'sports2020');
      persistence.write('tablescope.lastSession', 8);
      navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
    });

    it('keeps the saved one and does not open the only other one', async () => {
      const { page } = await openPage({ databases: [inventory], unavailable_db_ids: ['sports2020'] });

      expect(page.querySelector('[role=alert]')?.textContent).toContain(
        'The database "sports2020" cannot be read now. Try again, or choose another one.'
      );
      expect(page.querySelectorAll('button.database-card')).toHaveLength(1);
      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('sports2020');
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBe(8);
      expect(navigateSpy).not.toHaveBeenCalled();
    });

    it('opens the saved one with its session once it is back', async () => {
      const http = TestBed.inject(HttpTestingController);
      const { page, update } = await openPage({ databases: [inventory], unavailable_db_ids: ['sports2020'] });

      clickTryAgain(page);
      clickTryAgain(page);
      await update();
      expect(page.querySelector('button.button-primary')?.textContent).toContain('Trying again');
      http.expectOne(databasesUrl).flush({ databases: [sports, inventory] });
      await update();
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [{ session_id: 8, username: 'appuser' }] });
      await update();

      expect(TestBed.inject(SessionStoreService).activeSession()?.session_id).toBe(8);
      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
    });

    it('can try again more than once', async () => {
      const { page, update } = await openPage({ databases: [], unavailable_db_ids: ['sports2020'] });
      expect(page.textContent).toContain('The database "sports2020" cannot be read now. Try again in a moment.');
      expect(page.querySelector('.database-list')).toBeNull();

      for (let attempt = 1; attempt <= 2; attempt += 1) {
        clickTryAgain(page);
        TestBed.inject(HttpTestingController).expectOne(databasesUrl).flush({ databases: [], unavailable_db_ids: ['sports2020'] });
        await update();
        expect(page.querySelector('button.button-primary')?.textContent.trim()).toBe('Try again');
      }
    });

    it('can still try again after a failed request', async () => {
      const http = TestBed.inject(HttpTestingController);
      const { page, update } = await openPage({ databases: [inventory], unavailable_db_ids: ['sports2020'] });
      const button = page.querySelector('button.button-primary');

      for (let attempt = 1; attempt <= 2; attempt += 1) {
        clickTryAgain(page);
        http.expectOne(databasesUrl).flush(null, { status: 500, statusText: 'Internal Server Error' });
        await update();
        expect(page.querySelector('[role=alert]')?.textContent).toContain('Failed to load databases from the server.');
        // The same button, so that it keeps the keyboard focus
        expect(page.querySelector('button.button-primary')).toBe(button);
        expect(page.querySelector('.database-list')).toBeNull();
      }
      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('sports2020');

      clickTryAgain(page);
      http.expectOne(databasesUrl).flush({ databases: [sports, inventory] });
      await update();
      http.expectOne(`${databasesUrl}/sports2020/sessions`).flush({ sessions: [{ session_id: 8, username: 'appuser' }] });
      await update();
      expect(TestBed.inject(SessionStoreService).activeSession()?.session_id).toBe(8);
      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
    });

    it('lets the user choose another one, without the saved session', async () => {
      const { page, update } = await openPage({ databases: [inventory], unavailable_db_ids: ['sports2020'] });

      clickDatabase(page, 0);
      TestBed.inject(HttpTestingController).expectOne(`${databasesUrl}/inventory/sessions`).flush({ sessions: [] });
      await update();

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('inventory');
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
      expect(navigateSpy).toHaveBeenCalledWith('/monitor');
    });

    it('does not say that none are configured if none can be read', async () => {
      const { page } = await openPage({ databases: [], unavailable_db_ids: ['inventory', 'other'] });

      expect(page.textContent).toContain('None of the databases of this server can be read now.');
      expect(page.textContent).not.toContain('configured');
      // It was removed, unlike the two others
      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBeNull();
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
    });

    it('opens the only one that can be read if the saved one was removed', async () => {
      await openPage({ databases: [inventory], unavailable_db_ids: ['other'] });

      expect(TestBed.inject(DatabaseStoreService).activeDatabaseId()).toBe('inventory');
      expect(TestBed.inject(SessionStoreService).activeSessionId()).toBeNull();
    });
  });
});
