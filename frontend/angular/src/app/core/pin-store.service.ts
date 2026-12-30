import { Injectable, computed } from '@angular/core';

import { databaseScopedSignal } from './database-scoped-signal.utility';

function parsePins(stored: unknown): readonly string[] {
  return Array.isArray(stored) ? stored.filter((entry) => typeof entry === 'string') : [];
}

@Injectable({
  providedIn: 'root'
})
export class PinStoreService {
  private readonly pins = databaseScopedSignal('tablescope.pins', parsePins, []);
  private readonly pinnedTables = computed(() => new Set(this.pins.value()));

  public isPinned(tableName: string): boolean {
    return this.pinnedTables().has(tableName);
  }

  public togglePin(tableName: string): void {
    const pins = this.pins.value();
    this.pins.set(this.isPinned(tableName) ? pins.filter((name) => name !== tableName) : [...pins, tableName]);
  }
}
