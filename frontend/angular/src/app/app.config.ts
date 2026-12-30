import type { ApplicationConfig } from '@angular/core';
import { provideHttpClient } from '@angular/common/http';
import { inject, provideAppInitializer, provideBrowserGlobalErrorListeners } from '@angular/core';
import { provideRouter, withHashLocation } from '@angular/router';

import { ConfigService } from './core/config.service';
import { StartupNavigationService } from './core/startup-navigation.service';
import { routes } from './app.routes';

export const appConfig: ApplicationConfig = {
  providers: [
    provideBrowserGlobalErrorListeners(),
    provideHttpClient(),
    provideAppInitializer(async () => {
      const startupNavigation = inject(StartupNavigationService);
      // Requests need the configured API base, so load it first
      await inject(ConfigService).load();
      // Not awaited: the app shows its own progress instead of a blank page
      void startupNavigation.restoreSelection();
    }),
    provideRouter(routes, withHashLocation())
  ]
};
