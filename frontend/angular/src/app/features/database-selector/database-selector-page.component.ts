import { Component, inject, signal } from '@angular/core';
import type { OnDestroy, OnInit } from '@angular/core';
import { Router } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { ApiService } from '../../core/api.service';
import { DatabaseStoreService, type DatabaseEntry } from '../../core/database-store.service';
import { describeRequestFailure } from '../../core/request-failure.utility';
import { ServerStoreService } from '../../core/server-store.service';
import { getSessionsFromResponse } from '../../core/session-response.utility';
import { SessionStoreService } from '../../core/session-store.service';

function getDatabaseDescription(database: DatabaseEntry): string | null {
  const parts = [database.host, database.platform].filter(
    (value): value is string => typeof value === 'string' && value.length > 0
  );

  return parts.length > 0 ? parts.join(' · ') : null;
}

interface Problem {
  message: string;
  canRetry: boolean;
  // The list may be out of date, or opening one of its databases does not work
  hidesList: boolean;
}

@Component({
  selector: 'app-database-selector-page',
  template: `
    <section class="page" aria-labelledby="database-selector-title">
      <header class="page__header">
        <h1 id="database-selector-title">Select a database</h1>
        <p>Choose a database from the active server before opening the monitor.</p>
      </header>

      @if (loading()) {
        <p class="status-message" role="status">Loading databases…</p>
      } @else {
        @if (problem(); as problem) {
          <div class="card database-message" role="alert">
            <p>{{ problem.message }}</p>
            <div class="database-message__actions">
              @if (problem.canRetry) {
                <button type="button" class="button-primary" (click)="tryAgain()">
                  {{ retrying() ? 'Trying again…' : 'Try again' }}
                </button>
              }
              <button type="button" class="button-secondary" (click)="goBackToServerSelector()">
                Back to server selector
              </button>
            </div>
          </div>
        }
        @if (!problem()?.hidesList && databaseStore.databases().length > 0) {
          <ul class="database-list" aria-label="Available databases">
            @for (database of databaseStore.databases(); track database.db_id) {
              <li>
                <button
                  type="button"
                  class="database-card"
                  (click)="selectDatabase(database.db_id)"
                >
                  <span class="database-card__title">{{ database.label }}</span>
                  <span class="database-card__meta">{{ database.db_id }}</span>
                  @if (databaseDescription(database); as description) {
                    <span class="database-card__meta">{{ description }}</span>
                  }
                </button>
              </li>
            }
          </ul>
        }
      }
    </section>
  `,
  styles: `
    :host {
      display: block;
    }

    .database-message {
      justify-items: start;
    }

    .database-message p {
      margin: 0;
      font-size: 0.8125rem;
    }

    .database-message__actions {
      display: flex;
      flex-wrap: wrap;
      gap: 0.5rem;
    }

    .database-message + .database-list {
      margin-top: 1rem;
    }

    .database-list {
      list-style: none;
      padding: 0;
      margin: 0;
      display: grid;
      gap: 0.5rem;
    }

    .database-card {
      width: 100%;
      display: grid;
      gap: 0.25rem;
      padding: 0.875rem;
      font-family: inherit;
      text-align: left;
      background: var(--surface-color);
      color: var(--text-color);
    }

    .database-card:hover:not(:disabled) {
      border-color: var(--focus-color);
    }

    .database-card__title {
      font-weight: 600;
      font-size: 0.875rem;
    }

    .database-card__meta,
    .status-message {
      color: var(--muted-color);
      font-size: 0.75rem;
    }
  `
})
export class DatabaseSelectorPageComponent implements OnInit, OnDestroy {
  private readonly router = inject(Router);
  private readonly apiService = inject(ApiService);
  private readonly serverStore = inject(ServerStoreService);
  protected readonly databaseStore = inject(DatabaseStoreService);
  private readonly sessionStore = inject(SessionStoreService);

  protected readonly loading = signal(true);
  protected readonly problem = signal<Problem | null>(null);
  protected readonly retrying = signal(false);
  protected initializePromise: Promise<void> | null = null;
  // Goes up with every choice and when the page closes, so that older replies can be ignored
  private selectionAttempt = 0;

  public ngOnInit(): void {
    this.initializePromise = this.initialize();
  }

  public ngOnDestroy(): void {
    this.selectionAttempt += 1;
  }

  // The message stays meanwhile, so that the button keeps the keyboard focus
  protected async tryAgain(): Promise<void> {
    if (this.retrying()) {
      return;
    }

    this.retrying.set(true);
    await this.initialize();
    this.retrying.set(false);
  }

  private async initialize(): Promise<void> {
    const attempt = this.selectionAttempt;
    const activeServer = this.serverStore.activeServer();
    if (activeServer === null) {
      await this.router.navigateByUrl('/servers');
      return;
    }

    // The current database stays selected, so the user can go back to it if this fails
    let databaseToOpen: DatabaseEntry | null | undefined;
    try {
      const response = await firstValueFrom(this.apiService.getDatabases(activeServer.baseUrl));
      if (attempt !== this.selectionAttempt) {
        return;
      }

      const { databases, unavailable_db_ids: unavailableIds = [] } = response;
      const wasUnavailable = this.databaseStore.isActiveDatabaseUnavailable();
      this.databaseStore.setDatabases(databases, unavailableIds);
      if (this.databaseStore.activeDatabaseId() === null) {
        this.sessionStore.clearSessions();
      }

      this.problem.set(this.findProblem(databases, unavailableIds));
      if (this.problem() !== null) {
        return;
      }

      // The user was waiting for the last database, so it opens as soon as it is back
      databaseToOpen = wasUnavailable ? this.databaseStore.activeDatabase() : null;
      databaseToOpen ??= databases.length === 1 ? databases[0] : undefined;
    } catch (error) {
      if (attempt !== this.selectionAttempt) {
        return;
      }

      this.problem.set({
        message: `Failed to load databases from the server. ${describeRequestFailure(error)}`,
        canRetry: true,
        hidesList: true
      });
      console.error('Failed to load databases:', error);
    } finally {
      this.loading.set(false);
    }

    if (databaseToOpen) {
      await this.selectDatabase(databaseToOpen.db_id);
    }
  }

  private findProblem(databases: DatabaseEntry[], unavailableIds: string[]): Problem | null {
    if (this.databaseStore.isActiveDatabaseUnavailable()) {
      const advice = databases.length === 0 ? 'Try again in a moment.' : 'Try again, or choose another one.';
      const message = `The database "${this.databaseStore.activeDatabaseId() ?? ''}" cannot be read now. ${advice}`;
      return { message, canRetry: true, hidesList: false };
    }

    if (databases.length > 0) {
      return null;
    }

    return unavailableIds.length > 0
      ? { message: 'None of the databases of this server can be read now. Try again in a moment.', canRetry: true, hidesList: false }
      : { message: 'No databases are configured for this server. Choose a different server.', canRetry: false, hidesList: false };
  }

  protected async goBackToServerSelector(): Promise<void> {
    await this.router.navigateByUrl('/servers');
  }

  protected databaseDescription(database: DatabaseEntry): string | null {
    return getDatabaseDescription(database);
  }

  protected async selectDatabase(databaseId: string): Promise<void> {
    const isCurrent = this.databaseStore.activeDatabaseId() === databaseId;
    if (!isCurrent) {
      if (!this.databaseStore.selectDatabase(databaseId)) {
        // The monitor would open the previous database
        return;
      }

      this.sessionStore.clearSessions();
    }

    this.selectionAttempt += 1;
    const attempt = this.selectionAttempt;

    // The current database keeps its session and baselines. A saved session that is not in the list,
    // as after a failed start, has to be checked first
    const hasUncheckedSession = this.sessionStore.activeSessionId() !== null && this.sessionStore.activeSession() === null;
    if (!isCurrent || hasUncheckedSession) {
      await this.loadSessions(databaseId, attempt);
    }

    if (attempt === this.selectionAttempt) {
      await this.openMonitor();
    }
  }

  private async loadSessions(databaseId: string, attempt: number): Promise<void> {
    const activeServer = this.serverStore.activeServer();
    if (activeServer === null) {
      return;
    }

    try {
      const response = await firstValueFrom(this.apiService.getSessions(activeServer.baseUrl, databaseId));
      if (attempt === this.selectionAttempt) {
        this.sessionStore.setSessions(getSessionsFromResponse(response));
      }
    } catch {
      // A saved session stays, and the monitor checks it before it shows its activity
    }
  }

  private async openMonitor(): Promise<void> {
    try {
      await this.router.navigateByUrl('/monitor');
    } catch (error) {
      // Only a reload helps if a part of the app could not be loaded
      this.problem.set({ message: 'Could not open the monitor. Reload the page and try again.', canRetry: false, hidesList: true });
      console.error('Failed to open the monitor:', error);
    }
  }
}
