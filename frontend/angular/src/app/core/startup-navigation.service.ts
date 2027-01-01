import { Injectable, inject, signal } from '@angular/core';
import { Router } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { ApiService } from './api.service';
import { DatabaseStoreService } from './database-store.service';
import { describeRequestFailure } from './request-failure.utility';
import { ServerStoreService, type ServerEntry } from './server-store.service';
import { getSessionsFromResponse } from './session-response.utility';
import { SessionStoreService } from './session-store.service';

/**
 * Returns the user to the server, database and session they used last.
 * If that fails, the saved selection is kept so that connecting again can restore it.
 */
@Injectable({
  providedIn: 'root'
})
export class StartupNavigationService {
  private readonly apiService = inject(ApiService);
  private readonly databaseStore = inject(DatabaseStoreService);
  private readonly router = inject(Router);
  private readonly serverStore = inject(ServerStoreService);
  private readonly sessionStore = inject(SessionStoreService);

  private readonly connectingToState = signal<string | null>(null);
  private readonly failureState = signal<string | null>(null);
  private attempt = 0;

  // Name of the server being restored, or null when nothing is in progress.
  public readonly connectingTo = this.connectingToState.asReadonly();
  // Why the last selection could not be restored, for display to the user.
  public readonly failure = this.failureState.asReadonly();

  public async restoreSelection(): Promise<void> {
    this.attempt += 1;
    const attempt = this.attempt;
    this.failureState.set(null);

    const server = this.serverStore.activeServer();
    if (server === null) {
      await this.router.navigateByUrl('/servers');
      return;
    }

    this.connectingToState.set(server.name);
    let destination = '/servers';
    try {
      destination = await this.restoreFrom(server, attempt);
    } catch (error) {
      this.fail(attempt, `Could not connect to "${server.name}". ${describeRequestFailure(error)}`);
    }

    if (attempt === this.attempt) {
      await this.router.navigateByUrl(destination);
      this.connectingToState.set(null);
    }
  }

  // Stops waiting for the server and lets the user choose another one.
  public async cancel(): Promise<void> {
    this.attempt += 1;
    await this.router.navigateByUrl('/servers');
    this.connectingToState.set(null);
  }

  public clearFailure(): void {
    this.failureState.set(null);
  }

  private async restoreFrom(server: ServerEntry, attempt: number): Promise<string> {
    const health = await firstValueFrom(this.apiService.checkHealth(server.baseUrl));
    if (health.version !== '1') {
      this.fail(attempt, `"${server.name}" uses API version ${health.version}, which may be incompatible with this client.`);
      return '/servers';
    }

    const response = await firstValueFrom(this.apiService.getDatabases(server.baseUrl));
    if (attempt !== this.attempt) {
      return '/servers';
    }

    const { databases, unavailable_db_ids: unavailableIds = [] } = response;
    this.databaseStore.setDatabases(databases, unavailableIds);
    if (this.databaseStore.activeDatabaseId() === null) {
      // The saved session belongs to a database that is gone. Another one may use the same number
      this.sessionStore.clearSessions();
    }
    if (this.databaseStore.isActiveDatabaseUnavailable() || (databases.length === 0 && unavailableIds.length > 0)) {
      // That page explains it, and lets the user try again or choose another database
      return '/databases';
    }
    if (databases.length === 0) {
      this.fail(attempt, `No databases are configured for "${server.name}".`);
      return '/servers';
    }

    const onlyDatabase = databases.length === 1 ? databases[0] : undefined;
    if (this.databaseStore.activeDatabase() === null && onlyDatabase !== undefined) {
      this.databaseStore.selectDatabase(onlyDatabase.db_id);
    }

    const database = this.databaseStore.activeDatabase();
    if (database === null) {
      return '/databases';
    }

    await this.restoreSessions(server, database.db_id, attempt);
    return '/monitor';
  }

  private async restoreSessions(server: ServerEntry, databaseId: string, attempt: number): Promise<void> {
    try {
      const response = await firstValueFrom(this.apiService.getSessions(server.baseUrl, databaseId));
      if (attempt === this.attempt) {
        this.sessionStore.setSessions(getSessionsFromResponse(response));
      }
    } catch {
      // The saved session stays, and the monitor checks it before it shows its activity
    }
  }

  private fail(attempt: number, message: string): void {
    if (attempt === this.attempt) {
      this.failureState.set(message);
    }
  }
}
