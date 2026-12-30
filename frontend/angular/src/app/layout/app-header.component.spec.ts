import type { ComponentFixture } from '@angular/core/testing';
import { TestBed } from '@angular/core/testing';
import { By } from '@angular/platform-browser';

import { AppHeaderComponent } from './app-header.component';
import { ConfigService } from '../core/config.service';
import { DatabaseStoreService } from '../core/database-store.service';
import { PreferencesStoreService } from '../core/preferences-store.service';
import { ServerStoreService } from '../core/server-store.service';
import { StatsService } from '../core/stats.service';
import { VERSION } from '../environments/version';

describe('AppHeaderComponent', () => {
  let component: AppHeaderComponent;
  let fixture: ComponentFixture<AppHeaderComponent>;
  let serverStore: ServerStoreService;
  let databaseStore: DatabaseStoreService;
  let preferencesStore: PreferencesStoreService;
  let statsService: StatsService;

  beforeEach(async () => {
    globalThis.localStorage.clear();
    globalThis.document.body.className = '';
    globalThis.document.body.style.colorScheme = '';

    await TestBed.configureTestingModule({
      imports: [AppHeaderComponent],
      providers: [
        ConfigService,
        DatabaseStoreService,
        PreferencesStoreService,
        ServerStoreService,
        StatsService
      ]
    })
    .compileComponents();

    fixture = TestBed.createComponent(AppHeaderComponent);
    component = fixture.componentInstance;
    serverStore = TestBed.inject(ServerStoreService);
    databaseStore = TestBed.inject(DatabaseStoreService);
    preferencesStore = TestBed.inject(PreferencesStoreService);
    statsService = TestBed.inject(StatsService);

    fixture.detectChanges();
  });

  it('should create', () => {
    expect(component).toBeTruthy();
  });

  it('should display app name and logo', () => {
    const eyebrow = fixture.debugElement.query(By.css('.eyebrow'));
    expect((eyebrow.nativeElement as HTMLElement).textContent).toContain('TableScope');
    
    const logo = fixture.debugElement.query(By.css('.shell__logo'));
    expect(logo).toBeTruthy();
    expect((logo.nativeElement as HTMLElement).getAttribute('alt')).toBe('TableScope logo');
  });

  it('should display "No active server selected" when no server is selected', () => {
    // Remove any existing servers to ensure no server is selected
    const servers = serverStore.servers();
    for (const server of servers) {
      serverStore.removeServer(server.id);
    }
    fixture.detectChanges();

    const subtitle = fixture.debugElement.query(By.css('.subtitle'));
    expect((subtitle.nativeElement as HTMLElement).textContent).toContain('No active server selected');
  });

  it('should display server and database information when available', () => {
    // Add a server and select it
    serverStore.addServer({
      name: 'Test Server',
      baseUrl: 'http://test.com',
      description: ''
    });
    const serverId = serverStore.servers().find(s => s.baseUrl === 'http://test.com')?.id;
    serverStore.selectServer(serverId ?? '');
    
    // Add a database and select it
    databaseStore.setDatabases([{ db_id: 'test', label: 'Test DB', host: 'localhost', platform: 'Test' }]);
    databaseStore.selectDatabase('test');
    
    fixture.detectChanges();

    const subtitle = fixture.debugElement.query(By.css('.subtitle'));
    expect((subtitle.nativeElement as HTMLElement).textContent).toContain('Test Server');
    expect((subtitle.nativeElement as HTMLElement).textContent).toContain('Test DB');
  });

  it.each([
    { details: '254c2db · 2026-12-30', rows: [`Build ${VERSION}`, '254c2db · 2026-12-30'] },
    { details: '', rows: [`Build ${VERSION}`] }
  ])('shows the version, and "$details" below it', ({ details, rows }) => {
    Object.assign(TestBed.inject(ConfigService), { buildDetails: details });
    const built = TestBed.createComponent(AppHeaderComponent);
    built.detectChanges();
    const shown = [...(built.nativeElement as HTMLElement).querySelectorAll('.build-label > div')];

    expect(shown.map((row) => row.textContent.trim())).toEqual(rows);
  });

  it('should display build version', () => {
    const buildLabel = fixture.debugElement.query(By.css('.build-label'));
    expect((buildLabel.nativeElement as HTMLElement).textContent).toContain('Build');
  });

  it('should show connection status as connected when server is active and not stale', () => {
    // Add a server and select it
    serverStore.addServer({
      name: 'Test Server',
      baseUrl: 'http://test.com',
      description: ''
    });
    const serverId = serverStore.servers().find(s => s.baseUrl === 'http://test.com')?.id;
    serverStore.selectServer(serverId ?? '');
    
    // Add a database and select it
    databaseStore.setDatabases([{ db_id: 'test', label: 'Test DB', host: 'localhost', platform: 'Test' }]);
    databaseStore.selectDatabase('test');
    
    fixture.detectChanges();

    const statusElement = fixture.debugElement.query(By.css('.header-status'));
    expect((statusElement.nativeElement as HTMLElement).textContent).toContain('connected');
    expect((statusElement.nativeElement as HTMLElement).classList).toContain('header-status--connected');
  });

  it('should show connection status as stale when data is stale', () => {
    // Add a server and select it
    serverStore.addServer({
      name: 'Test Server',
      baseUrl: 'http://test.com',
      description: ''
    });
    const serverId = serverStore.servers().find(s => s.baseUrl === 'http://test.com')?.id;
    serverStore.selectServer(serverId ?? '');
    
    // Add a database and select it
    databaseStore.setDatabases([{ db_id: 'test', label: 'Test DB', host: 'localhost', platform: 'Test' }]);
    databaseStore.selectDatabase('test');
    
    // Force stale state by accessing the private signal after change detection
    fixture.detectChanges();
    (statsService as unknown as { staleState: { set: (value: boolean) => void } }).staleState.set(true);
    fixture.detectChanges();

    const statusElement = fixture.debugElement.query(By.css('.header-status'));
    expect((statusElement.nativeElement as HTMLElement).textContent).toContain('stale');
    expect((statusElement.nativeElement as HTMLElement).classList).toContain('header-status--stale');
  });

  it('should show no status element when no server is active', () => {
    // Remove any existing servers to ensure no server is selected
    const servers = serverStore.servers();
    for (const server of servers) {
      serverStore.removeServer(server.id);
    }
    fixture.detectChanges();

    // When no server is active, the status element should not be rendered at all
    const statusElement = fixture.debugElement.query(By.css('.header-status'));
    expect(statusElement).toBeNull();
    
    // Instead, we should see "No active server selected" in the subtitle
    const subtitle = fixture.debugElement.query(By.css('.subtitle'));
    expect((subtitle.nativeElement as HTMLElement).textContent).toContain('No active server selected');
  });

  it('should display sun icon in dark mode (to switch to light)', () => {
    preferencesStore.toggleTheme();
    fixture.detectChanges();

    const themeIcon = fixture.debugElement.query(By.css('.theme-toggle__icon'));
    expect(themeIcon).toBeTruthy();
    // In dark mode (isDarkMode = true), we show the sun icon to switch to light mode
    const pathElement = (themeIcon.nativeElement as HTMLElement).querySelector('path') as SVGPathElement;
    expect(pathElement.getAttribute('d')).toContain('M12 4.5a1 1 0 0 1 1 1V7');
  });

  it('should display moon icon in light mode (to switch to dark)', () => {
    // The default state is already light mode (isDarkMode = false)
    fixture.detectChanges();

    const themeIcon = fixture.debugElement.query(By.css('.theme-toggle__icon'));
    expect(themeIcon).toBeTruthy();
    // In light mode (isDarkMode = false), we show the moon icon to switch to dark mode
    const pathElement = (themeIcon.nativeElement as HTMLElement).querySelector('path') as SVGPathElement;
    expect(pathElement.getAttribute('d')).toContain('M15.735 3.43a1 1 0 0 1 .857 1.648');
  });

  it('should call toggleTheme when theme toggle button is clicked', () => {
    const toggleThemeSpy = vi.spyOn(preferencesStore, 'toggleTheme');
    const themeToggle = fixture.debugElement.query(By.css('.theme-toggle'));
    themeToggle.triggerEventHandler('click', null);

    expect(toggleThemeSpy).toHaveBeenCalledTimes(1);
  });

  it('should have correct accessibility attributes for theme toggle', () => {
    // The default state is already light mode (isDarkMode = false)
    fixture.detectChanges();

    const themeToggle = fixture.debugElement.query(By.css('.theme-toggle'));
    expect((themeToggle.nativeElement as HTMLElement).getAttribute('aria-label')).toBe('Use dark mode');
    expect((themeToggle.nativeElement as HTMLElement).getAttribute('title')).toBe('Use dark mode');
  });

  it('should update theme toggle label when dark mode changes', () => {
    preferencesStore.toggleTheme();
    fixture.detectChanges();

    const themeToggle = fixture.debugElement.query(By.css('.theme-toggle'));
    expect((themeToggle.nativeElement as HTMLElement).getAttribute('aria-label')).toBe('Use light mode');
    expect((themeToggle.nativeElement as HTMLElement).getAttribute('title')).toBe('Use light mode');
  });
});
