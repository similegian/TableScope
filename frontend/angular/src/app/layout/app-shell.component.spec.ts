import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';

import { routes } from '../app.routes';
import { DatabaseStoreService } from '../core/database-store.service';
import { PreferencesStoreService } from '../core/preferences-store.service';
import { ServerStoreService } from '../core/server-store.service';
import { StartupNavigationService } from '../core/startup-navigation.service';
import { StatsService } from '../core/stats.service';
import { AppShellComponent } from './app-shell.component';

describe('AppShellComponent', () => {
  beforeEach(async () => {
    globalThis.localStorage.clear();
    globalThis.document.body.className = '';
    globalThis.document.body.style.colorScheme = '';

    await TestBed.configureTestingModule({
      imports: [AppShellComponent],
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        provideRouter(routes),
        DatabaseStoreService,
        PreferencesStoreService,
        ServerStoreService,
        StatsService
      ]
    }).compileComponents();
  });

  it('renders the application logo from the shared assets path', () => {
    const fixture = TestBed.createComponent(AppShellComponent);

    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const logo = compiled.querySelector('img');

    expect(logo).toBeTruthy();
    expect(logo?.getAttribute('ngsrc') ?? logo?.getAttribute('src')).toContain('assets/logo.svg');
    expect(logo?.getAttribute('alt')).toBe('TableScope logo');
  });

  it('renders the build version in the header metadata', () => {
    const fixture = TestBed.createComponent(AppShellComponent);

    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.querySelector('.header-meta')?.textContent).toContain('Build');
  });

  it('renders grouped header actions for the compact mobile header layout', () => {
    const fixture = TestBed.createComponent(AppShellComponent);

    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;

    expect(compiled.querySelector('.header-actions')).toBeTruthy();
    expect(compiled.querySelector('.theme-toggle')).toBeTruthy();
    expect(compiled.querySelector('.build-label')).toBeTruthy();
  });

  it('says which server it is connecting to and offers a way out', async () => {
    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.addServer({ name: 'Slow server', baseUrl: 'http://localhost:3001', description: '' });
    serverStore.selectServer(serverStore.servers()[0]?.id ?? '');
    const fixture = TestBed.createComponent(AppShellComponent);
    void TestBed.inject(StartupNavigationService).restoreSelection();
    await fixture.whenStable();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.querySelector('[role="status"]')?.textContent).toContain('Connecting to Slow server');
    expect(compiled.querySelector('.header-status')?.textContent).toBe('connecting');

    compiled.querySelector<HTMLButtonElement>('.connecting button')?.click();
    await vi.waitFor(() => {
      expect(compiled.querySelector('.connecting')).toBeNull();
    });
  });

  it('shows a disconnected status when no server is active', () => {
    const fixture = TestBed.createComponent(AppShellComponent);
    const serverStore = TestBed.inject(ServerStoreService);

    fixture.detectChanges();

    // Remove any existing servers to ensure no server is selected
    const servers = serverStore.servers();
    for (const server of servers) {
      serverStore.removeServer(server.id);
    }
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    // When no server is active, the status element should not be rendered at all
    const status = compiled.querySelector('.header-status');

    expect(status).toBeNull();
    // Instead, we should see "No active server selected" in the subtitle
    expect(compiled.querySelector('.subtitle')?.textContent).toContain('No active server selected');
  });

  it('shows connected status when a server is active and stats are available', () => {
    const fixture = TestBed.createComponent(AppShellComponent);
    const serverStore = TestBed.inject(ServerStoreService);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const statsService = TestBed.inject(StatsService);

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

    void statsService.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush({
      timestamp: '2024-03-01T14:22:00Z',
      tables: []
    });

    void statsService.refresh();
    httpTestingController.expectOne('http://localhost:3001/api/databases/sports2020/stats').flush('error', {
      status: 500,
      statusText: 'Server Error'
    });

    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const status = compiled.querySelector('.header-status');
    const subtitle = compiled.querySelector('.subtitle');

    expect(status?.textContent).toContain('connected');
    expect(status?.className).toContain('header-status--connected');
    expect(subtitle?.textContent).toContain('Local');
    expect(subtitle?.querySelector('.header-status')).toBeTruthy();
    expect(compiled.querySelector('.header-meta')?.textContent).not.toContain('Auto-refresh');
  });

  it('toggles the theme from the header button', () => {
    const fixture = TestBed.createComponent(AppShellComponent);

    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const themeToggle = compiled.querySelector<HTMLButtonElement>('.theme-toggle');

    expect(themeToggle?.getAttribute('aria-label')).toBe('Use dark mode');
    expect(themeToggle?.querySelector('.theme-toggle__icon')).toBeTruthy();

    themeToggle?.click();
    fixture.detectChanges();

    expect(globalThis.document.body.classList.contains('theme-dark')).toBe(true);
    expect(compiled.querySelector('.theme-toggle')?.getAttribute('aria-label')).toBe('Use light mode');
  });
});
