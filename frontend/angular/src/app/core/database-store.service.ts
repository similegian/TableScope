import { Injectable, computed, signal } from '@angular/core';

import { parseText, persistedSignal } from './persisted-signal.utility';

export interface DatabaseEntry {
  db_id: string;
  label: string;
  host?: string;
  platform?: string;
  type?: string;
}

@Injectable({
  providedIn: 'root'
})
export class DatabaseStoreService {
  private readonly databasesState = signal<DatabaseEntry[]>([]);
  private readonly activeDatabaseIdState = persistedSignal('tablescope.lastDatabase', parseText);
  private readonly selectionVersionState = signal(0);

  public readonly databases = this.databasesState.asReadonly();
  public readonly activeDatabaseId = this.activeDatabaseIdState.value;
  public readonly activeDatabase = computed(() => {
    const activeDatabaseId = this.activeDatabaseId();
    return activeDatabaseId === null ? null : this.databasesState().find((database) => database.db_id === activeDatabaseId) ?? null;
  });
  public readonly selectionVersion = this.selectionVersionState.asReadonly();

  // Forgets the active database if it is not in the list
  public setDatabases(databases: DatabaseEntry[]): void {
    this.databasesState.set(databases);
    if (this.activeDatabase() === null) {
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
