import { inject, signal, type Signal } from '@angular/core';

import { PersistenceService } from './persistence.service';

export interface PersistedSignal<T> {
  readonly value: Signal<T>;
  // Null removes the saved value
  set(value: T): void;
}

export function parseText(stored: unknown): string | null {
  return typeof stored === 'string' ? stored : null;
}

/**
 * A signal that is restored from storage and saved on every change.
 * Anything can be in storage, so `parse` has to turn it into a valid value. It gets null when nothing is saved.
 */
export function persistedSignal<T>(key: string, parse: (stored: unknown) => T): PersistedSignal<T> {
  const persistence = inject(PersistenceService);
  const state = signal(parse(persistence.read(key)));

  return {
    value: state.asReadonly(),
    set: (value): void => {
      state.set(value);
      persistence.write(key, value);
    }
  };
}
