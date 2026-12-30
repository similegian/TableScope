import { Injectable, computed, signal } from '@angular/core';

const VERSION_KEY = 'tablescope.storageVersion';
// Raise this when a saved format changes, and convert older data in the constructor, before any store reads it
const STORAGE_VERSION = 1;

/**
Reads and writes `localStorage`. The app has to keep working when the browser blocks it or it is full.
*/
@Injectable({
  providedIn: 'root'
})
export class PersistenceService {
  private readonly saveFailedState = signal(false);
  private readonly warningDismissedState = signal(false);

  // True once a change could not be saved, until the user dismisses the warning for this visit
  public readonly showSaveWarning = computed(() => this.saveFailedState() && !this.warningDismissedState());

  public constructor() {
    if (this.read(VERSION_KEY) !== null) {
      return;
    }

    try {
      globalThis.localStorage.setItem(VERSION_KEY, String(STORAGE_VERSION));
    } catch (error) {
      // Nothing the user changed is lost, so this does not show the warning
      console.warn('Could not save the storage version.', error);
    }
  }

  public dismissSaveWarning(): void {
    this.warningDismissedState.set(true);
  }

  // Returns null if nothing usable is saved
  public read(key: string): unknown {
    try {
      return JSON.parse(globalThis.localStorage.getItem(key) ?? 'null') as unknown;
    } catch (error) {
      console.warn(`Could not read "${key}" from browser storage.`, error);
      return null;
    }
  }

  // Null removes the key
  public write(key: string, value: unknown): void {
    try {
      if (value === null) {
        globalThis.localStorage.removeItem(key);
      } else {
        globalThis.localStorage.setItem(key, JSON.stringify(value));
      }
    } catch (error) {
      console.warn(`Could not save "${key}" in browser storage.`, error);
      this.saveFailedState.set(true);
    }
  }
}
