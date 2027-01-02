import { TestBed, type ComponentFixture } from '@angular/core/testing';
import { of, throwError, timer, type Observable } from 'rxjs';
import { switchMap } from 'rxjs/operators';

import { ApiService, type IndexEntry, type IndexStatsResponseRow, type IndexesResponse, type SessionsResponse, type TableStatsResponse, type TableStatsResponseRow } from '../../core/api.service';
import { DatabaseStoreService } from '../../core/database-store.service';
import { FooterService } from '../../core/footer.service';
import { PollingService } from '../../core/polling.service';
import { PreferencesStoreService } from '../../core/preferences-store.service';
import { ServerStoreService } from '../../core/server-store.service';
import { SessionStoreService, type SessionEntry } from '../../core/session-store.service';
import { MonitorPageComponent } from './monitor-page.component';

function table(name: string, reads: number, others: Partial<TableStatsResponseRow> = {}): TableStatsResponseRow {
  return { table_name: name, reads, creates: 0, updates: 0, deletes: 0, ...others };
}

// The page runs with its real services. Only the server is faked, and like a real one it answers after a moment
class FakeServer {
  public tables: TableStatsResponseRow[] = [table('customer', 100), table('idle', 0)];
  public sessions: SessionEntry[] = [{ session_id: 7, username: 'app' }];
  public statsAreDown = false;
  public sessionsAreDown = false;
  public sessionsDelay = 5;
  public statsDelay = 5;
  public refreshCount = 0;
  public sessionsCount = 0;
  public lastSessionId: number | null | undefined;
  public countingSince: string | undefined;
  // The start of the session that has the chosen number, if the server sends it
  public sessionStartedAt: string | undefined;
  public indexList: Record<string, IndexEntry[]> = {};
  public indexStats: Record<string, IndexStatsResponseRow[]> = {};
  public indexListIsDown = false;
  public indexListCount = 0;
  public leavesIndexesOut = false;
  // Whether each request for the activity asked for the indexes
  public indexesAsked: boolean[] = [];

  public getIndexes(): Observable<IndexesResponse> {
    this.indexListCount += 1;
    return this.answer(this.indexListIsDown, () => ({
      tables: Object.entries(this.indexList).map(([name, indexes]) => ({ table_name: name, indexes }))
    }));
  }

  public getTableStats(sessionId: number | null | undefined, indexes = false): Observable<TableStatsResponse> {
    this.indexesAsked.push(indexes);
    this.lastSessionId = sessionId;
    return this.answer(this.statsAreDown, () => {
      this.refreshCount += 1;
      return {
        timestamp: `refresh ${String(this.refreshCount)}`,
        tables: indexes && !this.leavesIndexesOut ? this.tables.map((row) => ({ ...row, indexes: this.indexStats[row.table_name] ?? [] })) : this.tables,
        ...(this.countingSince !== undefined && { counting_since: this.countingSince }),
        ...(this.sessionStartedAt !== undefined && { session_started_at: this.sessionStartedAt })
      };
    }, this.statsDelay);
  }

  public getSessions(): Observable<SessionsResponse> {
    this.sessionsCount += 1;
    return this.answer(this.sessionsAreDown, () => ({ sessions: this.sessions }), this.sessionsDelay);
  }

  private answer<T>(isDown: boolean, body: () => T, delay = 5): Observable<T> {
    return timer(delay).pipe(switchMap(() => (isDown ? throwError(() => new Error('Server is down')) : of(body()))));
  }
}

// Lets the reading of a Reset arrive
function readingArrives(): Promise<void> {
  return new Promise((resolve) => {
    setTimeout(resolve, 20);
  });
}

describe('MonitorPageComponent', () => {
  let server: FakeServer;
  let fixture: ComponentFixture<MonitorPageComponent>;
  let page: HTMLElement;

  // eslint-disable-next-line @typescript-eslint/no-unnecessary-type-parameters -- names the kind of element, as querySelector does
  function find<T extends Element = HTMLElement>(selector: string): T {
    const element = page.querySelector<T>(selector);
    if (element === null) {
      throw new TypeError(`Nothing on the page matches ${selector}.`);
    }
    return element;
  }

  function texts(selector: string): string[] {
    return [...page.querySelectorAll(selector)].map((element) => element.textContent.trim());
  }

  function button(name: string): HTMLButtonElement {
    const match = [...page.querySelectorAll('button')].find((candidate) => candidate.textContent.includes(name));
    if (match === undefined) {
      throw new TypeError(`There is no "${name}" button.`);
    }
    return match;
  }

  function dropDown(label: string): HTMLSelectElement {
    return find<HTMLSelectElement>(`select[aria-label="${CSS.escape(label)}"]`);
  }

  async function click(element: HTMLElement): Promise<void> {
    element.click();
    await fixture.whenStable();
  }

  async function enter(field: HTMLInputElement | HTMLSelectElement, value: string): Promise<void> {
    field.value = value;
    field.dispatchEvent(new Event(field instanceof HTMLSelectElement ? 'change' : 'input'));
    await fixture.whenStable();
  }

  async function shown(text: string): Promise<void> {
    await vi.waitFor(() => {
      expect(page.textContent).toContain(text);
    });
  }

  async function refresh(): Promise<void> {
    const next = `refresh ${String(server.refreshCount + 1)}`;
    await click(button('Refresh'));
    await shown(next);
  }

  async function open(): Promise<void> {
    fixture = TestBed.createComponent(MonitorPageComponent);
    page = fixture.nativeElement as HTMLElement;
    await shown('refresh 1');
  }

  async function switchOn(): Promise<void> {
    const next = `refresh ${String(server.refreshCount + 1)}`;
    await click(toggle());
    await shown(next);
  }

  function goToPage(pageIndex: number): Promise<void> {
    TestBed.inject(FooterService).goToPage(pageIndex);
    return fixture.whenStable();
  }

  async function addRule(severity: 'warning' | 'critical', limit: string): Promise<void> {
    await enter(find<HTMLSelectElement>('#threshold-panel label:nth-of-type(2) select'), severity);
    await enter(find<HTMLInputElement>('#threshold-panel input'), limit);
    await click(button('Add rule'));
  }

  async function openWithAutoRefresh(): Promise<void> {
    vi.spyOn(TestBed.inject(PollingService), 'start');
    await open();
    await enter(dropDown('Auto-refresh interval'), '5');
  }

  // Runs the refresh that the interval would start
  async function autoRefresh(): Promise<void> {
    const start = vi.spyOn(TestBed.inject(PollingService), 'start');
    start.mock.lastCall?.[1]();
    await fixture.whenStable();
  }

  function indexRows(): string[][] {
    return [...page.querySelectorAll('.index-table tbody tr')].map((row) =>
      [...row.querySelectorAll('th, td')].map((cell) => cell.textContent.replaceAll(/\s+/gu, ' ').trim()));
  }

  function toggle(): HTMLInputElement {
    return find<HTMLInputElement>('.toggle-label ~ .toggle-label input');
  }

  async function expand(tableName: string): Promise<void> {
    await click(find(`button[aria-label="Indexes of ${tableName}"]`));
  }

  function customerReads(byNumber: number, byName: number): void {
    server.indexStats = { customer: [{ index_name: 'CustNum', reads: byNumber }, { index_name: 'Name', reads: byName }] };
  }

  function customerTotalReads(): string {
    return find('tr:first-child .metric-cell--reads .metric-value').textContent;
  }

  function tableNames(): string[] {
    return texts('.table-name-cell > span');
  }

  beforeEach(() => {
    globalThis.localStorage.clear();
    server = new FakeServer();

    const apiService = TestBed.inject(ApiService);
    vi.spyOn(apiService, 'getSessions').mockImplementation(() => server.getSessions());
    vi.spyOn(apiService, 'getTableStats').mockImplementation((_url, _database, sessionId, indexes) =>
      server.getTableStats(sessionId, indexes));
    vi.spyOn(apiService, 'getIndexes').mockImplementation(() => server.getIndexes());

    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.addServer({ name: 'Local', baseUrl: 'http://localhost:3001', description: '' });
    serverStore.selectServer(serverStore.servers()[0]?.id ?? '');
    const databaseStore = TestBed.inject(DatabaseStoreService);
    databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports' }]);
    databaseStore.selectDatabase('sports');
  });

  describe('index activity', () => {
    beforeEach(() => {
      TestBed.inject(DatabaseStoreService).setDatabases([
        { db_id: 'sports', label: 'Sports', index_activity: true },
        { db_id: 'other', label: 'Other', index_activity: true }
      ]);
      server.indexList = {
        customer: [
          { index_name: 'CustNum', primary: true, unique: true, fields: ['CustNum'] },
          { index_name: 'Name', fields: ['Name', 'CustNum'] }
        ],
        idle: []
      };
      customerReads(3, 40);
    });

    it('asks for no index data and shows no way to expand while it is off', async () => {
      await open();

      expect(toggle().checked).toBe(false);
      expect(server.indexListCount).toBe(0);
      expect(server.indexesAsked).toEqual([false]);
      expect(page.querySelector('.expand-button')).toBeNull();
    });

    it('is not offered for a database without index activity', async () => {
      TestBed.inject(DatabaseStoreService).setDatabases([{ db_id: 'sports', label: 'Sports' }]);
      TestBed.inject(PreferencesStoreService).setIndexActivity(true);
      await open();

      expect(page.textContent).not.toContain('Index activity');
      expect(server.indexListCount).toBe(0);
      expect(server.indexesAsked).toEqual([false]);
    });

    it('shows the indexes of a table, most reads first, once it is switched on', async () => {
      await open();
      await switchOn();
      await expand('customer');

      expect(indexRows()).toEqual([
        ['Name', '40', 'Name, CustNum'],
        ['CustNum (pu)primary, uniqueprimary, unique', '3', 'CustNum']
      ]);
      expect(find('button[aria-label="Indexes of customer"]').getAttribute('aria-expanded')).toBe('true');
      expect(server.indexListCount).toBe(1);
      expect(server.indexesAsked.at(-1)).toBe(true);

      await refresh();
      expect(server.indexListCount).toBe(1);
    });

    it('marks an index that is only primary or only unique', async () => {
      server.indexList = { customer: [{ index_name: 'CustNum', primary: true }, { index_name: 'Name', unique: true }] };
      await open();
      await switchOn();
      await expand('customer');

      expect(indexRows().map((row) => row[0])).toEqual(['Name (u)uniqueunique', 'CustNum (p)primaryprimary']);
    });

    it('is remembered', async () => {
      TestBed.inject(PreferencesStoreService).setIndexActivity(true);
      await open();
      await expand('customer');

      expect(toggle().checked).toBe(true);
      await vi.waitFor(() => {
        expect(indexRows()).toHaveLength(2);
      });
    });

    it('has nothing to compare with just after it is switched on in Since Last Refresh', async () => {
      TestBed.inject(PreferencesStoreService).setComparisonWindow('since_last_refresh');
      await open();
      await switchOn();
      await expand('customer');
      expect(indexRows().map((row) => row[1])).toEqual(['…', '…']);

      customerReads(4, 40);
      await refresh();
      expect(indexRows().map((row) => row[1])).toEqual(['1', '—']);
    });

    it('starts tables and indexes from one reading on Reset while it is off', async () => {
      await open();
      // Activity after the last refresh, before the Reset
      server.tables = [table('customer', 130), table('idle', 0)];
      customerReads(5, 41);
      await click(button('Reset'));
      await readingArrives();
      expect(server.indexesAsked).toEqual([false, true]);

      server.tables = [table('customer', 137), table('idle', 0)];
      customerReads(12, 43);
      await switchOn();
      await expand('customer');
      expect(customerTotalReads()).toBe('7');
      expect(indexRows().map((row) => row[1])).toEqual(['7', '2']);
    });

    it('starts the tables from the last data if the reading of a Reset fails', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      await open();
      server.tables = [table('customer', 130), table('idle', 0)];
      server.statsAreDown = true;
      await click(button('Reset'));
      await readingArrives();

      server.statsAreDown = false;
      await switchOn();
      await expand('customer');
      expect(customerTotalReads()).toBe('30');
      expect(indexRows().map((row) => row[1])).toEqual(['…', '…']);
    });

    it('says that it is resetting until the reading of a Reset is there', async () => {
      await open();
      await click(button('Reset'));
      expect(page.textContent).toContain('Resetting…');

      await readingArrives();
      expect(page.textContent).not.toContain('Resetting…');
      expect(page.textContent).toContain('Reset done.');

      await refresh();
      expect(page.textContent).not.toContain('Reset done.');
    });

    it('says so if the reading of a Reset fails', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      await open();
      server.statsAreDown = true;
      await click(button('Reset'));
      await readingArrives();
      expect(page.textContent).toContain('could not read new counters');
      expect(page.textContent).not.toContain('Reset done.');
    });

    // As when the account loses the right to read the index statistics for a moment
    it('does not start from a reading without the indexes', async () => {
      await open();
      server.tables = [table('customer', 130), table('idle', 0)];
      server.leavesIndexesOut = true;
      await click(button('Reset'));
      await readingArrives();
      expect(page.textContent).toContain('could not read new counters');

      server.leavesIndexesOut = false;
      server.tables = [table('customer', 137), table('idle', 0)];
      await switchOn();
      await expand('customer');
      expect(customerTotalReads()).toBe('37');
      expect(indexRows().map((row) => row[1])).toEqual(['…', '…']);
    });

    it('shows an index once if the list has its name twice', async () => {
      server.indexList = { customer: [{ index_name: 'Name' }, { index_name: 'Name' }] };
      await open();
      await switchOn();
      await expand('customer');
      expect(indexRows().map((row) => row[0])).toEqual(['Name']);
    });

    it('refuses counters with the same index twice', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      await open();
      server.indexStats = { customer: [{ index_name: 'Name', reads: 800 }, { index_name: 'Name', reads: 0 }] };
      await click(toggle());
      await shown('Could not refresh table activity data.');
    });

    it('leaves out indexes without reads with Hide Inactive, and says how many are not counted', async () => {
      server.indexStats = { customer: [{ index_name: 'CustNum', reads: 0 }, { index_name: 'Name', reads: 0, counted: false }] };
      await open();
      await switchOn();
      await expand('customer');
      expect(indexRows().map((row) => row[1])).toEqual(['—', 'not counted']);

      await click(find('.toggle-label input'));
      expect(find('.index-section').textContent).toContain('No index reads');
      expect(find('.index-section').textContent).toContain('does not count 1 of the indexes');
    });

    it('counts a table with index reads as active, only while it is on', async () => {
      server.tables = [table('customer', 0)];
      TestBed.inject(PreferencesStoreService).setHideInactive(true);
      await open();
      expect(tableNames()).toEqual([]);

      await switchOn();
      expect(tableNames()).toEqual(['customer']);

      await click(toggle());
      expect(tableNames()).toEqual([]);
    });

    it('shows an index without numbers as unknown, not as unused', async () => {
      server.indexStats = { customer: [{ index_name: 'CustNum', reads: 5 }] };
      await open();
      await switchOn();
      await expand('customer');

      expect(indexRows().map((row) => row[1])).toEqual(['5', '…']);
    });

    it('tells a table that is newer than the list from one without indexes', async () => {
      await open();
      await switchOn();
      server.tables = [...server.tables, table('newer', 1)];
      await refresh();
      await expand('newer');

      expect(texts('.index-section__text')).toEqual(['The indexes of this table are not known.']);
    });

    it('keeps sections open until another database is chosen', async () => {
      await open();
      await switchOn();
      await expand('customer');
      await expand('idle');
      expect(texts('.index-section__text')).toEqual(['No indexes']);

      await enter(dropDown('Session selector'), '7');
      await shown('refresh 3');
      expect(page.querySelectorAll('.index-section')).toHaveLength(2);

      fixture.destroy();
      TestBed.inject(DatabaseStoreService).selectDatabase('other');
      server.refreshCount = 0;
      await open();
      expect(page.querySelector('.index-section')).toBeNull();

      // Also back at the first one
      fixture.destroy();
      TestBed.inject(DatabaseStoreService).selectDatabase('sports');
      server.refreshCount = 0;
      await open();
      expect(page.querySelector('.index-section')).toBeNull();
    });

    it('keeps sections open when the same database is connected to again', async () => {
      await open();
      await switchOn();
      await expand('customer');

      fixture.destroy();
      const databaseStore = TestBed.inject(DatabaseStoreService);
      databaseStore.clearDatabases();
      TestBed.tick();
      databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports', index_activity: true }]);
      databaseStore.selectDatabase('sports');
      server.refreshCount = 0;
      await open();
      await vi.waitFor(() => {
        expect(indexRows()).toHaveLength(2);
      });
    });

    it('says when the names cannot be loaded, and tries again with the next refresh', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      server.indexListIsDown = true;
      await open();
      await switchOn();
      await expand('customer');
      await shown('Could not load the names of the indexes.');
      expect(find('.index-section').textContent).toContain('The indexes could not be loaded.');

      server.indexListIsDown = false;
      await refresh();
      await vi.waitFor(() => {
        expect(indexRows()).toHaveLength(2);
      });
      expect(page.textContent).not.toContain('Could not load the names');
    });
  });

  describe('table activity', () => {
    it('shows every table with its totals, busiest first', async () => {
      server.tables = [table('order', 5, { deletes: 1 }), table('customer', 20_000, { creates: 7, updates: 3 })];
      await open();

      expect(tableNames()).toEqual(['customer', 'order']);
      expect(texts('tr:first-child td .metric-value')).toEqual(['20,000', '7', '3', '—', '20,010']);
      expect(texts('.summary-card__value')).toEqual(['20.0K', '7', '3', '1']);
    });

    it('tells tables that the database does not count from those without activity', async () => {
      server.tables = [table('customer', 100), table('idle', 0), table('order', 0, { counted: false })];
      await open();

      expect(tableNames()).toEqual(['customer', 'idle', 'order']);
      expect(texts('tr:nth-child(2) td .metric-value')).toEqual(['—', '—', '—', '—', '—']);
      expect(texts('tr:nth-child(3) td')).toEqual(['not counted']);
      expect(find('.monitor-page__notice').textContent).toContain('1 of 3 tables');

      await click(find('.toggle-label input'));
      expect(tableNames()).toEqual(['customer']);
      expect(find('.monitor-page__notice').textContent).toContain('1 of 3 tables');

      server.tables = [table('customer', 100), table('idle', 0)];
      await refresh();
      expect(page.querySelector('.monitor-page__notice')).toBeNull();
    });

    it('says whether the database or only the chosen session has no numbers', async () => {
      server.tables = [];
      await open();
      expect(find('.placeholder-page').textContent).toContain('for this database');

      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');
      expect(find('.placeholder-page').textContent).toContain('for the selected session');
      expect(find('.placeholder-page').textContent).not.toContain('for this database');
    });

    it('shows only the error, not an empty database, when the first load fails', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      server.statsAreDown = true;
      fixture = TestBed.createComponent(MonitorPageComponent);
      page = fixture.nativeElement as HTMLElement;
      await shown('Could not refresh table activity data.');
      expect(page.querySelector('.placeholder-page')).toBeNull();
      expect(page.querySelector('.summary-card__value')).toBeNull();
      expect(button('Export').disabled).toBe(true);

      server.statsAreDown = false;
      await refresh();
      expect(tableNames()).toEqual(['customer', 'idle']);
      expect(texts('.summary-card__value')).toEqual(['100', '0', '0', '0']);
      expect(button('Export').disabled).toBe(false);
    });

    it('shows no totals until the first data is there', async () => {
      fixture = TestBed.createComponent(MonitorPageComponent);
      page = fixture.nativeElement as HTMLElement;
      fixture.detectChanges();
      expect(texts('.summary-card__value')).toEqual(['…', '…', '…', '…']);
      expect(button('Export').disabled).toBe(true);

      await shown('refresh 1');
      expect(texts('.summary-card__value')).toEqual(['100', '0', '0', '0']);
    });

    it('keeps the last data and marks it stale when a refresh fails, then recovers', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      await open();

      server.statsAreDown = true;
      await click(button('Refresh'));
      await shown('Could not refresh table activity data.');
      expect(find('.stale-banner').textContent).toContain('last successful refresh at refresh 1');
      expect(tableNames()).toEqual(['customer', 'idle']);

      server.statsAreDown = false;
      await refresh();
      expect(page.querySelector('.stale-banner')).toBeNull();
    });

    it('sorts by the chosen column and turns the order around on a second click', async () => {
      server.tables = [table('customer', 10, { creates: 1 }), table('order', 5, { creates: 9 }), table('invoice', 1, { creates: 4 })];
      await open();

      await click(button('Creates'));
      expect(tableNames()).toEqual(['order', 'invoice', 'customer']);
      await click(button('Creates'));
      expect(tableNames()).toEqual(['customer', 'invoice', 'order']);

      await click(button('Table '));
      expect(tableNames()).toEqual(['customer', 'invoice', 'order']);
    });
  });

  describe('comparison window', () => {
    it('counts from zero after a reset', async () => {
      await open();
      await click(button('Reset'));
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['—', '—']);

      server.tables = [table('customer', 130), table('idle', 0)];
      await refresh();
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['30', '—']);
    });

    it('keeps the chosen window, and its numbers, when the session changes', async () => {
      await open();
      await enter(dropDown('Comparison window'), 'since_last_refresh');
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');

      expect(dropDown('Comparison window').value).toBe('since_last_refresh');
      expect(find('.monitor-page__timestamp-bar').textContent).toContain('Since Last Refresh');

      server.tables = [table('customer', 140)];
      await refresh();
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['40']);
    });

    it('hides inactive tables for the last refresh window but lets the user show them again', async () => {
      await open();
      server.tables = [table('customer', 200), table('idle', 0)];
      await refresh();

      await enter(dropDown('Comparison window'), 'since_last_refresh');
      expect(tableNames()).toEqual(['customer']);

      const hideInactive = find<HTMLInputElement>('.toggle-label input');
      await click(hideInactive);
      expect(hideInactive.checked).toBe(false);
      expect(tableNames()).toEqual(['customer', 'idle']);
    });

    it('leaves inactive tables visible for the other windows', async () => {
      await open();
      await enter(dropDown('Comparison window'), 'since_database_start');

      expect(find('.monitor-page__timestamp-bar').textContent).toContain('Since Database Start');
      expect(tableNames()).toEqual(['customer', 'idle']);
    });
  });

  describe('when the database starts counting again', () => {
    const notice = 'The database started counting again';

    beforeEach(async () => {
      server.countingSince = '2026-03-08T06:00:00Z';
      server.tables = [table('customer', 100_000)];
      await open();
      await click(button('Reset'));
    });

    it.each([
      ['since_reset', 'Since Reset'],
      ['since_last_refresh', 'Since Last Refresh']
    ])('shows the activity since then in the window %s', async (comparisonWindow, label) => {
      await enter(dropDown('Comparison window'), comparisonWindow);
      await shown(`Window: ${label}`);

      server.countingSince = '2026-03-08T07:00:00Z';
      server.tables = [table('customer', 2000)];
      await refresh();
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['2,000']);
      expect(page.textContent).toContain(notice);
    });

    it('says so until the next reset', async () => {
      await refresh();
      expect(page.textContent).not.toContain(notice);

      server.countingSince = '2026-03-08T07:00:00Z';
      await refresh();
      await refresh();
      expect(page.textContent).toContain(notice);

      await click(button('Reset'));
      expect(page.textContent).not.toContain(notice);
      await refresh();
      expect(page.textContent).not.toContain(notice);
    });
  });

  describe('sessions', () => {
    it('asks for the chosen session only, and for all of them again', async () => {
      await open();
      expect(server.lastSessionId).toBeNull();

      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');
      expect(server.lastSessionId).toBe(7);

      await enter(dropDown('Session selector'), '');
      await shown('refresh 3');
      expect(server.lastSessionId).toBeNull();
    });

    it('shows that it is loading while it waits for the sessions', async () => {
      server.sessionsDelay = 50;
      fixture = TestBed.createComponent(MonitorPageComponent);
      page = fixture.nativeElement as HTMLElement;
      await fixture.whenStable();

      expect(server.refreshCount).toBe(0);
      expect(find('.monitor-page__refresh-status').textContent).toContain('Loading table activity…');
      expect(page.querySelector('.placeholder-page')).toBeNull();
      expect(button('Refresh').disabled).toBe(true);

      await shown('refresh 1');
      expect(button('Refresh').disabled).toBe(false);
    });

    it('keeps the time of the last update on screen during a refresh', async () => {
      await open();
      server.sessionsDelay = 50;
      await click(button('Refresh'));

      expect(button('Refresh').disabled).toBe(true);
      expect(find('.monitor-page__refresh-status').textContent).toContain('Last updated');
      expect(find('.monitor-page__refresh-status').textContent).not.toContain('Loading');
      await shown('refresh 2');
    });

    it('checks a chosen session before it loads its activity, replacing the refresh in progress', async () => {
      await open();
      server.sessionsDelay = 50;
      await click(button('Refresh'));

      await enter(dropDown('Session selector'), '7');
      expect(server.refreshCount).toBe(1);
      expect(find('.monitor-page__refresh-status').textContent).toContain('Loading table activity…');
      expect(page.querySelector('.placeholder-page')).toBeNull();
      await shown('refresh 2');
      await new Promise((resolve) => setTimeout(resolve, 80));

      expect(server.lastSessionId).toBe(7);
      expect(server.refreshCount).toBe(2);
    });

    it('does not load the activity of a chosen session that it cannot check', async () => {
      await open();
      server.sessionsAreDown = true;
      server.sessionsDelay = 50;
      await enter(dropDown('Session selector'), '7');
      await shown('Could not check that the selected session is still connected');

      expect(server.refreshCount).toBe(1);
      expect(page.querySelector('.activity-table')).toBeNull();
    });

    it('still updates the session list when a session is chosen during a refresh', async () => {
      await open();
      server.sessionsDelay = 50;
      server.sessions = [...server.sessions, { session_id: 21, username: 'batch' }];
      await click(button('Refresh'));
      await enter(dropDown('Session selector'), '7');

      await shown('21 · batch');
      expect(dropDown('Session selector').value).toBe('7');
    });

    it('returns to all sessions when the session has ended before it is chosen', async () => {
      await open();
      server.sessions = [{ session_id: 21, username: 'batch' }];
      await enter(dropDown('Session selector'), '7');

      await shown('21 · batch');
      await vi.waitFor(() => {
        expect(tableNames()).toEqual(['customer', 'idle']);
      });
      expect(server.lastSessionId).toBeNull();
      expect(dropDown('Session selector').value).toBe('');
    });

    it('lists a session without a username', async () => {
      server.sessions = [...server.sessions, { session_id: 21, username: null } as unknown as SessionEntry];
      await open();

      expect(texts('select[aria-label="Session selector"] option')).toEqual(['All sessions', '7 · app', '21 · unknown user']);
    });

    it('offers only all sessions when the list is empty, as for a database without counters per session', async () => {
      server.sessions = [];
      await open();

      expect(texts('select[aria-label="Session selector"] option')).toEqual(['All sessions']);
      expect(server.lastSessionId).toBeNull();
      expect(tableNames()).toEqual(['customer', 'idle']);
      expect(page.querySelector('[role="alert"]')).toBeNull();
    });

    it('shows the session that was restored at startup', async () => {
      const sessionStore = TestBed.inject(SessionStoreService);
      sessionStore.setSessions(server.sessions);
      sessionStore.selectSession(7);
      await open();

      expect(server.lastSessionId).toBe(7);
      expect(dropDown('Session selector').value).toBe('7');
    });

    it('returns to all sessions when the chosen one has ended', async () => {
      await open();
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');

      server.sessions = [{ session_id: 21, username: 'batch' }];
      await refresh();

      expect(server.lastSessionId).toBeNull();
      expect(dropDown('Session selector').value).toBe('');
      expect(texts('select[aria-label="Session selector"] option')).toEqual(['All sessions', '21 · batch']);
    });

    it('still refreshes the tables, and keeps the session list, when sessions cannot be loaded', async () => {
      await open();
      server.sessionsAreDown = true;
      await refresh();

      expect(texts('select[aria-label="Session selector"] option')).toEqual(['All sessions', '7 · app']);
      expect(page.querySelector('[role="alert"]')).toBeNull();
    });

    it('keeps the last data as stale when it cannot check the chosen session', async () => {
      await open();
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');

      server.sessionsAreDown = true;
      server.tables = [table('customer', 999)];
      await click(button('Refresh'));
      await shown('Could not check that the selected session is still connected');
      expect(server.refreshCount).toBe(2);
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['100', '—']);
      expect(TestBed.inject(FooterService).state()?.isStale).toBe(true);

      server.sessionsAreDown = false;
      await refresh();
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['999']);
      expect(page.querySelector('[role="alert"]')).toBeNull();
    });

    it('does not show all sessions as the restored one when it cannot check that', async () => {
      const sessionStore = TestBed.inject(SessionStoreService);
      sessionStore.setSessions(server.sessions);
      sessionStore.selectSession(7);
      server.sessionsAreDown = true;

      fixture = TestBed.createComponent(MonitorPageComponent);
      page = fixture.nativeElement as HTMLElement;
      await shown('Could not check that the selected session is still connected');
      expect(server.refreshCount).toBe(0);
    });

    it('rejects the activity of another session that got the number after the check', async () => {
      server.sessions = [{ session_id: 7, username: 'app', started_at: '2026-03-08T07:00:00Z' }];
      await open();
      server.sessionStartedAt = '2026-03-08T07:00:00Z';
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');
      expect(page.querySelector('[role="alert"]')).toBeNull();

      server.sessionStartedAt = '2026-03-08T07:30:00Z';
      server.tables = [table('customer', 999)];
      await click(button('Refresh'));
      await shown('its number belongs to another one now');
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['100', '—']);
    });

    it('remembers the start of the session when a later list leaves it out', async () => {
      server.sessions = [{ session_id: 7, username: 'app', started_at: '2026-03-08T07:00:00Z' }];
      await open();
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');

      server.sessions = [{ session_id: 7, username: 'app' }];
      server.sessionStartedAt = '2026-03-08T07:30:00Z';
      server.tables = [table('customer', 999)];
      await click(button('Refresh'));
      await shown('its number belongs to another one now');
      expect(texts('.metric-cell--reads .metric-value')).toEqual(['100', '—']);
    });
  });

  describe('leaving the page', () => {
    it('ignores sessions that arrive after another database was opened', async () => {
      await open();
      await click(button('Refresh'));
      fixture.destroy();

      const databaseStore = TestBed.inject(DatabaseStoreService);
      databaseStore.setDatabases([{ db_id: 'inventory', label: 'Inventory' }]);
      databaseStore.selectDatabase('inventory');
      const sessionStore = TestBed.inject(SessionStoreService);
      const sessions = [{ session_id: 30, username: 'stock' }];
      sessionStore.setSessions(sessions);
      sessionStore.selectSession(30);
      await new Promise((resolve) => setTimeout(resolve, 30));

      expect(sessionStore.sessions()).toEqual(sessions);
      expect(sessionStore.activeSessionId()).toBe(30);
      expect(server.refreshCount).toBe(1);
    });
  });

  describe('auto-refresh', () => {
    it('leaves the session list alone while it shows all sessions', async () => {
      await openWithAutoRefresh();
      const { sessionsCount } = server;
      await autoRefresh();
      await shown('refresh 2');

      expect(server.sessionsCount).toBe(sessionsCount);
    });

    it('does not show the activity of someone who got the number of the chosen session', async () => {
      server.sessions = [{ session_id: 7, username: 'app', started_at: '2026-03-08T07:00:00Z' }];
      await openWithAutoRefresh();
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');
      await autoRefresh();
      await shown('refresh 3');
      expect(server.lastSessionId).toBe(7);

      server.sessions = [{ session_id: 7, username: 'someone-else', started_at: '2026-03-08T07:30:00Z' }];
      await autoRefresh();
      await shown('refresh 4');
      expect(server.lastSessionId).toBeNull();
      expect(dropDown('Session selector').value).toBe('');
    });

    it('lets a slow refresh finish instead of starting another', async () => {
      await openWithAutoRefresh();
      server.statsDelay = 50;
      await autoRefresh();
      await autoRefresh();
      await shown('refresh 2');
      await new Promise((resolve) => setTimeout(resolve, 80));

      expect(server.refreshCount).toBe(2);
    });

    it('follows the chosen interval and stops when the page is left', async () => {
      await open();
      const polling = TestBed.inject(PollingService);
      expect(find('.monitor-page__timestamp-bar').textContent).toContain('Auto-refresh off');
      expect(find('.monitor-page__refresh-status').getAttribute('aria-live')).toBe('polite');
      expect(find('.monitor-page__refresh-status').textContent).not.toContain('Auto-refresh');

      await enter(dropDown('Auto-refresh interval'), '10');
      expect(find('.monitor-page__timestamp-bar').textContent).toContain('Auto-refresh every 10s');
      expect(find('.monitor-page__refresh-status').getAttribute('aria-live')).toBe('off');
      expect(polling.secondsUntilRefresh()).toBe(10);

      await enter(dropDown('Auto-refresh interval'), '0');
      expect(polling.secondsUntilRefresh()).toBeNull();

      await enter(dropDown('Auto-refresh interval'), '5');
      fixture.destroy();
      expect(polling.secondsUntilRefresh()).toBeNull();
    });
  });

  describe('filter and pins', () => {
    it('finds tables by part of their name, in any case', async () => {
      await open();
      await enter(find<HTMLInputElement>('.search-input'), 'CUST');
      expect(tableNames()).toEqual(['customer']);

      await enter(find<HTMLInputElement>('.search-input'), 'nothing like this');
      expect(find('.placeholder-page').textContent).toContain('No tables match');
    });

    it('keeps a pinned table on top and visible, whatever the sorting and filters', async () => {
      server.tables = [table('customer', 100), table('order', 50), table('idle', 0)];
      await open();
      await click(find('tr:last-child .pin-button'));
      expect(tableNames()).toEqual(['idle', 'customer', 'order']);

      await click(button('Reads'));
      await click(button('Reads'));
      expect(tableNames()).toEqual(['idle', 'order', 'customer']);

      await click(find('.toggle-label input'));
      await enter(find<HTMLInputElement>('.search-input'), 'cust');
      expect(tableNames()).toEqual(['idle', 'customer']);

      await click(find('tr:first-child .pin-button'));
      expect(tableNames()).toEqual(['customer']);
    });

  });

  describe('pages', () => {
    beforeEach(async () => {
      server.tables = Array.from({ length: 25 }, (_, index) => table(`table${String(index + 1).padStart(2, '0')}`, 100 - index));
      TestBed.inject(PreferencesStoreService).setPageSize(10);
      await open();
    });

    it('moves between pages and stays within them', async () => {
      const footer = TestBed.inject(FooterService);
      expect(tableNames()).toHaveLength(10);

      await goToPage(2);
      expect(tableNames()).toEqual(['table21', 'table22', 'table23', 'table24', 'table25']);
      expect(footer.state()?.pagination).toMatchObject({ pageIndex: 2, totalPages: 3, startRow: 21, endRow: 25, totalRows: 25 });

      await goToPage(99);
      expect(footer.state()?.pagination.pageIndex).toBe(2);
    });

    it('returns to the first page when the filter changes', async () => {
      await goToPage(2);
      await enter(find<HTMLInputElement>('.search-input'), 'table');
      expect(tableNames()[0]).toBe('table01');
    });

    it('hides the footer when the page is left', () => {
      const footer = TestBed.inject(FooterService);
      expect(footer.state()).not.toBeNull();

      fixture.destroy();

      expect(footer.state()).toBeNull();
    });
  });

  describe('thresholds', () => {
    beforeEach(async () => {
      await open();
      await click(button('Thresholds'));
    });

    it('accepts only a positive whole number', async () => {
      const limit = find<HTMLInputElement>('#threshold-panel input');
      expect(button('Add rule').disabled).toBe(true);
      expect(page.querySelector('.threshold-panel__validation')).toBeNull();

      await enter(limit, '-5');
      expect(button('Add rule').disabled).toBe(true);
      expect(find('.threshold-panel__validation').textContent).toContain('Enter a positive whole number');

      await enter(limit, '5');
      expect(button('Add rule').disabled).toBe(false);
      expect(page.querySelector('.threshold-panel__validation')).toBeNull();
    });

    it('marks matching tables and counts them in the footer', async () => {
      await addRule('warning', '50');
      expect(texts('.activity-table__row--warning .table-name-cell > span')).toEqual(['customer']);

      await addRule('critical', '100');
      expect(texts('.activity-table__row--critical .table-name-cell > span')).toEqual(['customer']);

      const footer = TestBed.inject(FooterService);
      expect(footer.state()).toMatchObject({ hasActiveThresholdRules: true, warningCount: 0, criticalCount: 1 });
    });

    it('updates a rule in place when its severity changes', async () => {
      await addRule('warning', '50');
      await click(button('Edit'));
      await enter(find<HTMLSelectElement>('#threshold-panel label:nth-of-type(2) select'), 'critical');
      await click(button('Save rule'));

      expect(texts('.threshold-rule-item__title')).toEqual(['Critical · Total']);
    });

    it('leaves edit mode when the rule being edited is deleted', async () => {
      await addRule('warning', '50');
      await click(button('Edit'));
      expect(find<HTMLInputElement>('#threshold-panel input').value).toBe('50');

      await click(button('Delete'));
      expect(texts('.threshold-rule-item__title')).toEqual([]);
      expect(button('Add rule').disabled).toBe(true);
    });

    it('returns the focus to the button that opened the panel', async () => {
      // As in Safari, clicking a button in jsdom does not focus it
      await click(find('dialog'));

      expect(document.activeElement).toBe(button('Thresholds'));
    });

    it('closes on a click outside and forgets the unfinished rule', async () => {
      await enter(find<HTMLInputElement>('#threshold-panel input'), '50');
      await click(find('dialog'));
      expect(page.querySelector('#threshold-panel')).toBeNull();

      await click(button('Thresholds'));
      expect(find<HTMLInputElement>('#threshold-panel input').value).toBe('');
    });
  });

  describe('export', () => {
    interface Download {
      name: string;
      content: string;
    }

    async function exportCsv(): Promise<Download> {
      let file: Blob | undefined;
      // jsdom has no object URLs, and following the link would leave the page
      vi.stubGlobal('URL', Object.assign(class extends URL {}, {
        createObjectURL: (blob: Blob) => {
          file = blob;
          return 'blob:export';
        },
        revokeObjectURL: vi.fn()
      }));
      const follow = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});

      try {
        await click(button('Export'));
        const link = follow.mock.instances[0] as HTMLAnchorElement | undefined;
        return { name: link?.download ?? '', content: await (file ?? new Blob()).text() };
      } finally {
        follow.mockRestore();
        vi.unstubAllGlobals();
      }
    }

    it('contains the visible rows in order, with their threshold status', async () => {
      server.tables = [table('customer', 100), table('odd,"name"', 5, { creates: 2 }), table('idle', 0)];
      await open();
      await click(button('Thresholds'));
      await enter(find<HTMLInputElement>('#threshold-panel input'), '50');
      await click(button('Add rule'));
      await click(find('.toggle-label input'));

      const { name, content } = await exportCsv();
      expect(name).toBe('tablescope_local_sports_since_reset_all-sessions_refresh-1.csv');
      expect(content.split('\n')).toEqual([
        'Table,Reads,Creates,Updates,Deletes,Total,Threshold',
        'customer,100,0,0,0,100,Warning',
        '"odd,""name""",5,2,0,0,7,None'
      ]);
    });

    it('names the session and warns about stale data', async () => {
      vi.spyOn(console, 'error').mockImplementation(() => {});
      await open();
      await enter(dropDown('Session selector'), '7');
      await shown('refresh 2');
      server.statsAreDown = true;
      await click(button('Refresh'));
      await shown('Could not refresh table activity data.');

      const { name } = await exportCsv();
      expect(name).toBe('tablescope_local_sports_since_reset_session-7_refresh-2_STALE.csv');
    });
  });
});
