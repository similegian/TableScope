import { Injectable, computed, signal } from '@angular/core';

import { parseText, persistedSignal } from './persisted-signal.utility';

export interface DatabaseEntry {
  db_id: string;
  label: string;
  host?: string;
  platform?: string;
  type?: string;
  // True if the server can tell the reads of the indexes
  index_activity?: boolean;
}

@Injectable({
  providedIn: 'root'
})
export class DatabaseStoreService {
  private readonly databasesState = signal<DatabaseEntry[]>([]);
  private readonly unavailableIdsState = signal<string[]>([]);
  private readonly activeDatabaseIdState = persistedSignal('tablescope.lastDatabase', parseText);
  private readonly selectionVersionState = signal(0);

  public readonly databases = this.databasesState.asReadonly();
  public readonly activeDatabaseId = this.activeDatabaseIdState.value;
  public readonly activeDatabase = computed(() => {
    const activeDatabaseId = this.activeDatabaseId();
    return activeDatabaseId === null ? null : this.databasesState().find((database) => database.db_id === activeDatabaseId) ?? null;
  });
  // The server still knows the active database, but cannot read it now
  public readonly isActiveDatabaseUnavailable = computed(() => {
    const activeDatabaseId = this.activeDatabaseId();
    return activeDatabaseId !== null && this.activeDatabase() === null && this.unavailableIdsState().includes(activeDatabaseId);
  });
  public readonly selectionVersion = this.selectionVersionState.asReadonly();

  // Forgets the active database if it is not in the list, unless it is only unavailable
  public setDatabases(databases: DatabaseEntry[], unavailableIds: string[] = []): void {
    this.databasesState.set(databases);
    this.unavailableIdsState.set(unavailableIds);
    if (this.activeDatabase() === null && !this.isActiveDatabaseUnavailable()) {
      this.setActiveDatabaseId(null);
    }
  }

  // Returns false if the database is not in the list
  public selectDatabase(databaseId: string): boolean {
    if (this.databasesState().every((database) => database.db_id !== databaseId)) {
      return false;
    }

    this.setActiveDatabaseId(databaseId);
    return true;
  }

  public clearDatabases(): void {
    this.setDatabases([]);
  }

  private setActiveDatabaseId(databaseId: string | null): void {
    if (databaseId !== this.activeDatabaseId()) {
      this.activeDatabaseIdState.set(databaseId);
      this.selectionVersionState.update((version) => version + 1);
    }
  }
}
