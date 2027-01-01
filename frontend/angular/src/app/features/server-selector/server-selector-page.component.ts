import { Component, computed, inject, signal } from '@angular/core';
import type { OnDestroy } from '@angular/core';
import { Router } from '@angular/router';
import { firstValueFrom } from 'rxjs';

import { ApiService } from '../../core/api.service';
import { DatabaseStoreService } from '../../core/database-store.service';
import { StartupNavigationService } from '../../core/startup-navigation.service';
import { describeRequestFailure } from '../../core/request-failure.utility';
import { ServerStoreService, type ServerEntry } from '../../core/server-store.service';
import { SessionStoreService } from '../../core/session-store.service';
import { ServerFormDialogComponent, type ServerFormValue } from './server-form-dialog.component';
import { ModalDialogDirective } from '../../shared/directives/modal-dialog.directive';
import { UnifiedErrorComponent } from '../../shared/unified-error/unified-error.component';

interface IncompatibleServerWarning {
  baseUrl: string;
  serverId: string;
  version: string;
}

@Component({
  selector: 'app-server-selector-page',
  imports: [ModalDialogDirective, ServerFormDialogComponent, UnifiedErrorComponent],
  templateUrl: './server-selector-page.component.html',
  styleUrl: './server-selector-page.component.css'
})
export class ServerSelectorPageComponent implements OnDestroy {
  private readonly router = inject(Router);
  private readonly apiService = inject(ApiService);
  private readonly databaseStore = inject(DatabaseStoreService);
  private readonly sessionStore = inject(SessionStoreService);
  protected readonly serverStore = inject(ServerStoreService);
  protected readonly startupNavigation = inject(StartupNavigationService);

  protected readonly errorMessage = signal<string | null>(null);
  protected readonly incompatibleVersionMessage = signal<string | null>(null);
  protected readonly incompatibleServerWarning = signal<IncompatibleServerWarning | null>(null);
  protected readonly connectingBaseUrl = signal<string | null>(null);
  protected readonly editingServerId = signal<string | null>(null);
  protected readonly serverFormValue = signal<ServerFormValue | null>(null);
  protected readonly maintenanceModalOpen = signal(false);
  protected readonly deletingServer = signal<ServerEntry | null>(null);
  protected readonly formSubmissionError = signal<string | null>(null);
  // Goes up with every connection and when the page closes, so that older replies can be ignored
  private connectionAttempt = 0;
  protected readonly hasServers = computed(() => this.serverStore.servers().length > 0);

  public ngOnDestroy(): void {
    this.connectionAttempt += 1;
  }

  protected saveServer(formValue: ServerFormValue): void {
    const editingServerId = this.editingServerId();
    const previousBaseUrl = this.serverStore.activeServer()?.baseUrl;
    const problem = editingServerId === null
      ? this.serverStore.addServer(formValue)
      : this.serverStore.updateServer(editingServerId, formValue);

    // Show a problem in the form, which stays open so nothing typed is lost
    if (problem !== null) {
      this.formSubmissionError.set(problem);
      return;
    }

    if (this.serverStore.activeServer()?.baseUrl !== previousBaseUrl) {
      // Another server may use the same session numbers
      this.sessionStore.clearSessions();
    }

    this.closeMaintenanceModal();
  }

  protected requestRemoveServer(server: ServerEntry): void {
    this.editingServerId.set(null);
    this.serverFormValue.set(null);
    this.deletingServer.set(server);
    this.maintenanceModalOpen.set(true);
  }

  protected confirmRemoveServer(): void {
    const server = this.deletingServer();
    if (server === null) {
      return;
    }

    this.removeServer(server.id);
    this.closeMaintenanceModal();
  }

  protected removeServer(serverId: string): void {
    if (this.editingServerId() === serverId) {
      this.resetForm();
    }

    this.serverStore.removeServer(serverId);
  }

  protected startEditing(server: ServerEntry): void {
    this.editingServerId.set(server.id);
    this.serverFormValue.set({
      name: server.name,
      baseUrl: server.baseUrl,
      description: server.description
    });
    this.deletingServer.set(null);
    this.maintenanceModalOpen.set(true);
  }

  protected openAddServerModal(): void {
    this.editingServerId.set(null);
    this.serverFormValue.set(null);
    this.deletingServer.set(null);
    this.maintenanceModalOpen.set(true);
  }

  protected cancelEditing(): void {
    this.closeMaintenanceModal();
  }

  protected async selectServer(serverId: string): Promise<void> {
    const server = this.serverStore.servers().find(s => s.id === serverId);
    if (!server) {
      return;
    }
    await this.connectToServer(server.baseUrl, serverId);
  }

  protected async proceedWithIncompatibleServer(): Promise<void> {
    const warning = this.incompatibleServerWarning();
    if (warning === null) {
      return;
    }

    this.errorMessage.set(null);
    this.incompatibleVersionMessage.set(null);
    this.incompatibleServerWarning.set(null);
    this.startupNavigation.clearFailure();
    if (!this.serverStore.selectServer(warning.serverId)) {
      this.errorMessage.set('This server is no longer saved.');
      return;
    }
    this.clearDatabasesAndSessions();
    await this.router.navigateByUrl('/databases');
  }

  protected goBackFromIncompatibleServerWarning(): void {
    this.incompatibleVersionMessage.set(null);
    this.incompatibleServerWarning.set(null);
    this.connectingBaseUrl.set(null);
  }

  protected isEditing(serverId: string): boolean {
    return this.editingServerId() === serverId;
  }

  private async connectToServer(baseUrl: string, serverId: string): Promise<void> {
    this.connectionAttempt += 1;
    const attempt = this.connectionAttempt;
    this.errorMessage.set(null);
    this.incompatibleVersionMessage.set(null);
    this.incompatibleServerWarning.set(null);
    this.connectingBaseUrl.set(baseUrl);
    const previousServerId = this.serverStore.activeServerId();

    try {
      const healthResponse = await firstValueFrom(this.apiService.checkHealth(baseUrl));
      if (attempt !== this.connectionAttempt) {
        return;
      }

      if (healthResponse.version !== '1') {
        this.incompatibleServerWarning.set({
          baseUrl,
          serverId,
          version: healthResponse.version
        });
        this.incompatibleVersionMessage.set(
          `Server API version ${healthResponse.version} may be incompatible with this client.`
        );
        return;
      }

      if (!this.serverStore.selectServer(serverId)) {
        this.errorMessage.set('This server is no longer saved.');
        return;
      }
      // After a failed start, or while it cannot be read, the last database is still saved, so return to it
      const isSelectionKept = this.startupNavigation.failure() !== null || this.databaseStore.isActiveDatabaseUnavailable();
      if (isSelectionKept && serverId === previousServerId) {
        await this.startupNavigation.restoreSelection();
        return;
      }
      this.startupNavigation.clearFailure();
      this.clearDatabasesAndSessions();
      await this.router.navigateByUrl('/databases');
    } catch (error) {
      if (attempt === this.connectionAttempt) {
        this.errorMessage.set(`Could not connect to the selected server. ${describeRequestFailure(error)}`);
      }
    } finally {
      if (attempt === this.connectionAttempt) {
        this.connectingBaseUrl.set(null);
      }
    }
  }

  // These belong to the server that was used before
  private clearDatabasesAndSessions(): void {
    this.databaseStore.clearDatabases();
    this.sessionStore.clearSessions();
  }

  private resetForm(): void {
    this.editingServerId.set(null);
    this.serverFormValue.set(null);
  }

  private closeMaintenanceModal(): void {
    this.resetForm();
    this.deletingServer.set(null);
    this.maintenanceModalOpen.set(false);
    this.formSubmissionError.set(null);
  }
}
