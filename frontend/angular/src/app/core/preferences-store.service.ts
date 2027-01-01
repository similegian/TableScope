import { DOCUMENT } from '@angular/common';
import { Injectable, computed, effect, inject } from '@angular/core';

import { persistedSignal } from './persisted-signal.utility';
import type { ComparisonWindow } from './stats.service';

export type ThemeMode = 'light' | 'dark';

// 0 is off
export const AUTO_REFRESH_INTERVALS = [0, 3, 5, 10, 30] as const;
export type AutoRefreshIntervalSeconds = (typeof AUTO_REFRESH_INTERVALS)[number];

interface Preferences {
  themeMode: ThemeMode;
  comparisonWindow: ComparisonWindow;
  hideInactive: boolean;
  indexActivity: boolean;
  pageSize: number;
  autoRefreshIntervalSeconds: AutoRefreshIntervalSeconds;
}

const COMPARISON_WINDOWS: readonly ComparisonWindow[] = ['since_reset', 'since_last_refresh', 'since_database_start'];
const PAGE_SIZES: readonly number[] = [10, 25, 50, 100];

function parsePreferences(stored: unknown): Preferences {
  const saved = (typeof stored === 'object' && stored !== null ? stored : {}) as Partial<Record<keyof Preferences, unknown>>;
  return {
    themeMode: saved.themeMode === 'dark' ? 'dark' : 'light',
    comparisonWindow: COMPARISON_WINDOWS.find((value) => value === saved.comparisonWindow) ?? 'since_reset',
    hideInactive: saved.hideInactive === true,
    indexActivity: saved.indexActivity === true,
    pageSize: PAGE_SIZES.find((value) => value === saved.pageSize) ?? 50,
    autoRefreshIntervalSeconds: AUTO_REFRESH_INTERVALS.find((value) => value === saved.autoRefreshIntervalSeconds) ?? 0
  };
}

@Injectable({
  providedIn: 'root'
})
export class PreferencesStoreService {
  private readonly document = inject(DOCUMENT);
  private readonly preferences = persistedSignal('tablescope.prefs', parsePreferences);

  public readonly themeMode = computed(() => this.preferences.value().themeMode);
  public readonly isDarkMode = computed(() => this.themeMode() === 'dark');
  public readonly comparisonWindow = computed(() => this.preferences.value().comparisonWindow);
  public readonly hideInactive = computed(() => this.preferences.value().hideInactive);
  public readonly indexActivity = computed(() => this.preferences.value().indexActivity);
  public readonly pageSize = computed(() => this.preferences.value().pageSize);
  public readonly autoRefreshIntervalSeconds = computed(() => this.preferences.value().autoRefreshIntervalSeconds);

  public constructor() {
    effect(() => {
      const { body } = this.document;
      body.classList.toggle('theme-dark', this.isDarkMode());
      body.classList.toggle('theme-light', !this.isDarkMode());
      body.style.colorScheme = this.themeMode();
    });
  }

  public toggleTheme(): void {
    this.update({ themeMode: this.isDarkMode() ? 'light' : 'dark' });
  }

  public setHideInactive(hideInactive: boolean): void {
    this.update({ hideInactive });
  }

  public setIndexActivity(indexActivity: boolean): void {
    this.update({ indexActivity });
  }

  public setComparisonWindow(comparisonWindow: ComparisonWindow): void {
    this.update({ comparisonWindow });
  }

  public setPageSize(pageSize: number): void {
    this.update({ pageSize });
  }

  public setAutoRefreshIntervalSeconds(autoRefreshIntervalSeconds: AutoRefreshIntervalSeconds): void {
    this.update({ autoRefreshIntervalSeconds });
  }

  private update(changes: Partial<Preferences>): void {
    this.preferences.set({ ...this.preferences.value(), ...changes });
  }
}
