import { Component, inject } from '@angular/core';
import { NgOptimizedImage } from '@angular/common';

import { ConfigService } from '../core/config.service';
import { DatabaseStoreService } from '../core/database-store.service';
import { PreferencesStoreService } from '../core/preferences-store.service';
import { ServerStoreService } from '../core/server-store.service';
import { StartupNavigationService } from '../core/startup-navigation.service';
import { StatsService } from '../core/stats.service';

@Component({
  selector: 'app-header',
  imports: [NgOptimizedImage],
  templateUrl: './app-header.component.html',
  styleUrl: './app-header.component.css'
})
export class AppHeaderComponent {
  protected readonly logoAltText = 'TableScope logo';
  protected readonly logoHeight = 56;
  protected readonly logoWidth = 56;
  protected readonly logoPath = 'assets/logo.svg';
  protected readonly configService = inject(ConfigService);
  protected readonly databaseStore = inject(DatabaseStoreService);
  protected readonly preferencesStore = inject(PreferencesStoreService);
  protected readonly serverStore = inject(ServerStoreService);
  protected readonly statsService = inject(StatsService);
  private readonly startupNavigation = inject(StartupNavigationService);

  protected toggleTheme(): void {
    this.preferencesStore.toggleTheme();
  }

  protected themeToggleLabel(): string {
    return this.preferencesStore.isDarkMode() ? 'Use light mode' : 'Use dark mode';
  }

  protected connectionStatusLabel(): 'disconnected' | 'connecting' | 'stale' | 'connected' {
    if (this.serverStore.activeServer() === null || this.startupNavigation.failure() !== null) {
      return 'disconnected';
    }

    if (this.startupNavigation.connectingTo() !== null) {
      return 'connecting';
    }

    return this.statsService.isStale() ? 'stale' : 'connected';
  }

  protected connectionStatusClassName(): string {
    return `header-status header-status--${this.connectionStatusLabel()}`;
  }

}
