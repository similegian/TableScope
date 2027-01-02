import { Injectable, computed, effect, inject, signal } from '@angular/core';
import { firstValueFrom } from 'rxjs';

import { ApiService, type IndexEntry } from './api.service';
import { DatabaseStoreService } from './database-store.service';
import { PreferencesStoreService } from './preferences-store.service';
import { describeRequestFailure } from './request-failure.utility';
import { ServerStoreService } from './server-store.service';

type IndexList = ReadonlyMap<string, readonly IndexEntry[]>;

// Belongs to one selection of a database
interface PerDatabase<T> {
  database: string;
  value: T;
}

// Whether index activity is shown, the names of the indexes, and which tables show them
@Injectable({
  providedIn: 'root'
})
export class IndexActivityService {
  private readonly apiService = inject(ApiService);
  private readonly serverStore = inject(ServerStoreService);
  private readonly databaseStore = inject(DatabaseStoreService);
  private readonly preferencesStore = inject(PreferencesStoreService);

  private readonly listState = signal<PerDatabase<IndexList | null> | null>(null);
  private readonly errorState = signal<PerDatabase<string> | null>(null);
  private readonly expandedState = signal<ReadonlySet<string>>(new Set<string>());
  private expandedDatabase: string | null = null;
  private readonly database = computed(() => `${String(this.serverStore.selectionVersion())}/${String(this.databaseStore.selectionVersion())}`);

  public readonly supported = computed(() => this.databaseStore.activeDatabase()?.index_activity === true);
  public readonly enabled = computed(() => this.supported() && this.preferencesStore.indexActivity());
  // Null until the names are loaded
  public readonly indexes = computed(() => this.current(this.listState()));
  public readonly errorMessage = computed(() => this.current(this.errorState()));
  public readonly expandedTables = this.expandedState.asReadonly();

  public constructor() {
    // Sections stay open when the same database is connected to again, and close when another one is chosen
    effect(() => {
      const serverId = this.serverStore.activeServerId();
      const databaseId = this.databaseStore.activeDatabaseId();
      if (serverId === null || databaseId === null) {
        return;
      }

      const database = `${serverId}/${databaseId}`;
      if (this.expandedDatabase !== null && this.expandedDatabase !== database) {
        this.expandedState.set(new Set<string>());
      }
      this.expandedDatabase = database;
    });
  }

  // Does nothing if the names are there or on their way. After a failure, it tries again
  public async loadIndexes(): Promise<void> {
    const database = this.database();
    const activeServer = this.serverStore.activeServer();
    const activeDatabase = this.databaseStore.activeDatabase();
    if (activeServer === null || activeDatabase === null || this.listState()?.database === database) {
      return;
    }

    const pending: PerDatabase<IndexList | null> = { database, value: null };
    this.listState.set(pending);
    try {
      const response = await firstValueFrom(this.apiService.getIndexes(activeServer.baseUrl, activeDatabase.db_id));
      if (this.listState() === pending) {
        this.listState.set({ database, value: new Map(response.tables.map((table) => [table.table_name, table.indexes])) });
        this.errorState.set(null);
      }
    } catch (error) {
      console.error('Could not load the indexes.', error);
      if (this.listState() === pending) {
        this.listState.set(null);
        this.errorState.set({ database, value: `Could not load the names of the indexes. ${describeRequestFailure(error)}` });
      }
    }
  }

  // So that the next load sees indexes that were created or removed meanwhile
  public forgetIndexes(): void {
    this.listState.set(null);
    this.errorState.set(null);
  }

  public toggleTable(tableName: string): void {
    const expanded = new Set(this.expandedTables());
    if (!expanded.delete(tableName)) {
      expanded.add(tableName);
    }
    this.expandedState.set(expanded);
  }

  private current<T>(state: PerDatabase<T> | null): T | null {
    return state !== null && state.database === this.database() ? state.value : null;
  }
}
