import { TestBed } from '@angular/core/testing';
import { Router } from '@angular/router';
import { provideRouter } from '@angular/router';
import { Location } from '@angular/common';
import type { Routes } from '@angular/router';

import { routes } from './app.routes';
import { DatabaseStoreService } from './core/database-store.service';
import { ServerStoreService } from './core/server-store.service';

describe('app.routes', () => {
  let router: Router;
  let location: Location;
  let serverStore: ServerStoreService;
  let databaseStore: DatabaseStoreService;

  beforeEach(async () => {
    await TestBed.configureTestingModule({
      providers: [
        provideRouter(routes),
        ServerStoreService,
        DatabaseStoreService
      ]
    }).compileComponents();

    router = TestBed.inject(Router);
    location = TestBed.inject(Location);
    serverStore = TestBed.inject(ServerStoreService);
    databaseStore = TestBed.inject(DatabaseStoreService);
  });

  describe('route configuration', () => {
    it('should have correct routes defined', () => {
      expect(routes).toHaveLength(5);

      // Test basic route structure without complex type assertions
      expect(routes[0]).toMatchObject({
        path: '',
        pathMatch: 'full',
        redirectTo: 'servers'
      });

      expect(routes[1]).toMatchObject({
        path: 'servers'
      });
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect(typeof (routes[1] as any).loadComponent).toBe('function');

      expect(routes[2]).toMatchObject({
        path: 'databases'
      });
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect(typeof (routes[2] as any).loadComponent).toBe('function');
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect(Array.isArray((routes[2] as any).canActivate)).toBe(true);
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect((routes[2] as any).canActivate).toHaveLength(1);

      expect(routes[3]).toMatchObject({
        path: 'monitor'
      });
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect(typeof (routes[3] as any).loadComponent).toBe('function');
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect(Array.isArray((routes[3] as any).canActivate)).toBe(true);
      // eslint-disable-next-line @typescript-eslint/no-unsafe-member-access, @typescript-eslint/no-explicit-any
      expect((routes[3] as any).canActivate).toHaveLength(2);

      expect(routes[4]).toMatchObject({
        path: '**',
        redirectTo: 'servers'
      });
    });
  });

  describe('lazy loading', () => {
    it('should load server selector component', async () => {
      const routeWithLoadComponent = routes[1] as Routes[number] & { loadComponent: () => Promise<unknown> };
      const component = await routeWithLoadComponent.loadComponent();

      const expected = await import('./features/server-selector/server-selector-page.component');

      expect(component).toBe(expected.ServerSelectorPageComponent);
    });

    it('should load database selector component', async () => {
      const routeWithLoadComponent = routes[2] as Routes[number] & { loadComponent: () => Promise<unknown> };
      const component = await routeWithLoadComponent.loadComponent();

      const expected = await import('./features/database-selector/database-selector-page.component');

      expect(component).toBe(expected.DatabaseSelectorPageComponent);
    });

    it('should load monitor component', async () => {
      const routeWithLoadComponent = routes[3] as Routes[number] & { loadComponent: () => Promise<unknown> };
      const component = await routeWithLoadComponent.loadComponent();

      const expected = await import('./features/monitor/monitor-page.component');

      expect(component).toBe(expected.MonitorPageComponent);
    });
  });

  describe('route protection integration', () => {
    it('should protect databases route with server guard', () => {
      const databasesRoute = routes[2] as Routes[number] & { canActivate: (() => unknown)[] };
      
      expect(databasesRoute.canActivate).toBeDefined();
      expect(databasesRoute.canActivate).toHaveLength(1);
      expect(databasesRoute.canActivate[0]).toBeInstanceOf(Function);
    });

    it('should protect monitor route with both guards', () => {
      const monitorRoute = routes[3] as Routes[number] & { canActivate: (() => unknown)[] };
      
      expect(monitorRoute.canActivate).toBeDefined();
      expect(monitorRoute.canActivate).toHaveLength(2);
      expect(monitorRoute.canActivate[0]).toBeInstanceOf(Function);
      expect(monitorRoute.canActivate[1]).toBeInstanceOf(Function);
    });

    it('should not protect servers route', () => {
      const serversRoute = routes[1] as Routes[number];
      
      expect(serversRoute.canActivate).toBeUndefined();
    });
  });

  describe('wildcard route', () => {
    it('should redirect unknown routes to servers', () => {
      const wildcardRoute = routes[4];
      
      expect(wildcardRoute?.path).toBe('**');
      expect(wildcardRoute?.redirectTo).toBe('servers');
    });
  });

  describe('access to pages', () => {
    it('opens databases only once a server is selected', async () => {
      // No active server - this should trigger the first branch (redirect)
      expect(serverStore.activeServer()).toBeNull();
      
      // Try to navigate to databases - should be redirected to servers
      await router.navigate(['/databases']);
      
      // Should be redirected to servers (first branch of guard)
      expect(location.path()).toBe('/servers');
      
      // Set up an active server - this should trigger the second branch (allow access)
      serverStore.addServer({
        name: 'Test Server',
        baseUrl: 'http://localhost:3001',
        description: 'Test server'
      });
      
      const server = serverStore.servers()[0];
      if (server === undefined) {
        throw new TypeError('Expected a saved server.');
      }
      serverStore.selectServer(server.id);
      
      // Now try to navigate to databases again - should be allowed
      await router.navigate(['/databases']);
      
      // Should stay on databases (second branch of guard)
      expect(location.path()).toBe('/databases');
    });

    it('opens the monitor only once a database is selected', async () => {
      // First set up an active server (required for monitor route)
      serverStore.addServer({
        name: 'Test Server',
        baseUrl: 'http://localhost:3001',
        description: 'Test server'
      });
      
      const server = serverStore.servers()[0];
      if (server === undefined) {
        throw new TypeError('Expected a saved server.');
      }
      serverStore.selectServer(server.id);
      
      // No active database - this should trigger the first branch (redirect)
      expect(databaseStore.activeDatabase()).toBeNull();
      
      // Try to navigate to monitor - should be redirected to databases
      await router.navigate(['/monitor']);
      
      // Should be redirected to databases (first branch of guard)
      expect(location.path()).toBe('/databases');
      
      // Set up an active database - this should trigger the second branch (allow access)
      databaseStore.setDatabases([
        {
          db_id: 'test_db',
          label: 'Test Database'
        }
      ]);
      databaseStore.selectDatabase('test_db');
      
      // Now try to navigate to monitor again - should be allowed
      await router.navigate(['/monitor']);
      
      // Should stay on monitor (second branch of guard)
      expect(location.path()).toBe('/monitor');
    });
  });
});
