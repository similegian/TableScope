import { computed, inject, signal } from '@angular/core';

import { DatabaseStoreService } from './database-store.service';
import { PersistenceService } from './persistence.service';
import type { PersistedSignal } from './persisted-signal.utility';
import { ServerStoreService } from './server-store.service';

/**
 * Like `persistedSignal`, but with a separate value for every database. It follows the active database.
 * Without one, the value is `empty` and changes are ignored.
 */
export function databaseScopedSignal<T>(storageKey: string, parse: (stored: unknown) => T, empty: T): PersistedSignal<T> {
  const persistence = inject(PersistenceService);
  const databaseStore = inject(DatabaseStoreService);
  const serverStore = inject(ServerStoreService);

  function load(): Map<string, T> {
    const stored = persistence.read(storageKey);
    return typeof stored === 'object' && stored !== null && !Array.isArray(stored)
      ? new Map(Object.entries(stored).map(([key, entry]) => [key, parse(entry)]))
      : new Map<string, T>();
  }

  const entries = signal<ReadonlyMap<string, T>>(load());
  const activeKey = computed(() => {
    const server = serverStore.activeServer();
    const databaseId = databaseStore.activeDatabaseId();
    return server === null || databaseId === null ? null : `${server.id}::${databaseId}`;
  });

  return {
    value: computed(() => entries().get(activeKey() ?? '') ?? empty),
    set: (value): void => {
      const key = activeKey();
      if (key === null) {
        return;
      }

      entries.update((current) => new Map(current).set(key, value));
      // Another tab may have saved something for other databases, so change only this one
      persistence.write(storageKey, Object.fromEntries(load().set(key, value)));
    }
  };
}
