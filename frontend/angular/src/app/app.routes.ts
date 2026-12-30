import type { Routes } from '@angular/router';
import type { Type } from '@angular/core';
import { inject } from '@angular/core';
import { Router, type CanActivateFn } from '@angular/router';

import { DatabaseStoreService } from './core/database-store.service';
import { ServerStoreService } from './core/server-store.service';

const requireActiveServer: CanActivateFn = () => {
  const serverStore = inject(ServerStoreService);
  const router = inject(Router);

  return serverStore.activeServer() === null ? router.createUrlTree(['/servers']) : true;
};

const requireActiveDatabase: CanActivateFn = () => {
  const databaseStore = inject(DatabaseStoreService);
  const router = inject(Router);

  return databaseStore.activeDatabase() === null ? router.createUrlTree(['/databases']) : true;
};

export const routes: Routes = [
  {
    path: '',
    pathMatch: 'full',
    redirectTo: 'servers'
  },
  {
    path: 'servers',
    loadComponent: async (): Promise<Type<unknown>> => {
      const component = await import('./features/server-selector/server-selector-page.component');

      return component.ServerSelectorPageComponent;
    }
  },
  {
    path: 'databases',
    loadComponent: async (): Promise<Type<unknown>> => {
      const component = await import('./features/database-selector/database-selector-page.component');

      return component.DatabaseSelectorPageComponent;
    },
    canActivate: [requireActiveServer]
  },
  {
    path: 'monitor',
    loadComponent: async (): Promise<Type<unknown>> => {
      const component = await import('./features/monitor/monitor-page.component');

      return component.MonitorPageComponent;
    },
    canActivate: [requireActiveServer, requireActiveDatabase]
  },
  {
    path: '**',
    redirectTo: 'servers'
  }
];
