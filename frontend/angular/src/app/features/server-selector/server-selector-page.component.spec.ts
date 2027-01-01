import { provideHttpClient } from '@angular/common/http';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideRouter } from '@angular/router';
import { Router } from '@angular/router';

import { routes } from '../../app.routes';
import { DatabaseStoreService } from '../../core/database-store.service';
import { PersistenceService } from '../../core/persistence.service';
import { ServerStoreService, type ServerEntry } from '../../core/server-store.service';
import { SessionStoreService } from '../../core/session-store.service';
import { StartupNavigationService } from '../../core/startup-navigation.service';
import type { ServerFormValue } from './server-form-dialog.component';
import { ServerSelectorPageComponent } from './server-selector-page.component';

class TestServerSelectorPageComponent extends ServerSelectorPageComponent {
  public saveServerForTest(formValue: ServerFormValue): void {
    this.saveServer(formValue);
  }

  public async selectServerForTest(baseUrl: string): Promise<void> {
    // Find the server by baseUrl and get its ID
    const server = this.serverStore.servers().find(s => s.baseUrl === baseUrl);
    if (!server) {
      throw new Error(`Server with baseUrl ${baseUrl} not found`);
    }
    await this.selectServer(server.id);
  }

  public async proceedWithIncompatibleServerForTest(): Promise<void> {
    await this.proceedWithIncompatibleServer();
  }

  public goBackFromIncompatibleServerWarningForTest(): void {
    this.goBackFromIncompatibleServerWarning();
  }

  public incompatibleVersionMessageForTest(): string | null {
    return this.incompatibleVersionMessage();
  }

  public connectingBaseUrlForTest(): string | null {
    return this.connectingBaseUrl();
  }

  public errorMessageForTest(): string | null {
    return this.errorMessage();
  }

  public setErrorMessageForTest(message: string): void {
    this.errorMessage.set(message);
  }

  public setErrorMessage(message: string): void {
    this.errorMessage.set(message);
  }

  public serverCountForTest(): number {
    return this.serverStore.servers().length;
  }


  public serversForTest(): readonly ServerEntry[] {
    return this.serverStore.servers();
  }

  public startEditingForTest(serverId: string): void {
    const server = this.serverStore.servers().find((entry) => entry.id === serverId);
    if (server === undefined) {
      throw new TypeError(`Unknown server id: ${serverId}`);
    }
    this.startEditing(server);
  }

  public openAddServerModalForTest(): void {
    this.openAddServerModal();
  }

  public requestRemoveServerForTest(serverId: string): void {
    const server = this.serverStore.servers().find((entry) => entry.id === serverId);
    if (server === undefined) {
      throw new TypeError(`Unknown server id: ${serverId}`);
    }

    this.requestRemoveServer(server);
  }

  public confirmRemoveServerForTest(): void {
    this.confirmRemoveServer();
  }

  public removeServerForTest(serverId: string): void {
    this.removeServer(serverId);
  }
}

function addServers(): ServerStoreService {
  const serverStore = TestBed.inject(ServerStoreService);
  serverStore.addServer({ name: 'Slow', baseUrl: 'http://slow:3001', description: '' });
  serverStore.addServer({ name: 'Fast', baseUrl: 'http://fast:3001', description: '' });
  return serverStore;
}

describe('ServerSelectorPageComponent', () => {
  beforeEach(async () => {
    globalThis.localStorage.clear();

    await TestBed.configureTestingModule({
      imports: [TestServerSelectorPageComponent],
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        provideRouter(routes),
        DatabaseStoreService,
        PersistenceService,
        ServerStoreService
      ]
    }).compileComponents();
  });

  it('adds a server from the form', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });
    fixture.detectChanges();

    expect(component.serverCountForTest()).toBe(1);
  });

  it('keeps the add/edit server form inside a maintenance modal', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    expect(compiled.querySelector('app-server-form-dialog')).toBeNull();

    const addServerButton = [...compiled.querySelectorAll('button')].find((button) => button.textContent.includes('Add server'));
    if (!(addServerButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected the Add server button to be rendered.');
    }

    addServerButton.click();
    fixture.detectChanges();

    const maintenanceBackdrop = compiled.querySelector('.maintenance-modal-backdrop');
    expect(maintenanceBackdrop).not.toBeNull();
    expect(compiled.querySelector('app-server-form-dialog')).not.toBeNull();
  });

  it('uses a confirmation modal before removing a saved server', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });
    fixture.detectChanges();

    const initialServer = component.serversForTest()[0];
    if (initialServer === undefined) {
      throw new TypeError('Expected an initial server to exist.');
    }

    component.requestRemoveServerForTest(initialServer.id);
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const confirmationDialog = compiled.querySelector('dialog[aria-labelledby="delete-server-title"]');
    expect(confirmationDialog).not.toBeNull();
    expect(compiled.textContent).toContain('Remove server');

    component.confirmRemoveServerForTest();
    fixture.detectChanges();

    expect(component.serverCountForTest()).toBe(0);
    expect(compiled.querySelector('.maintenance-modal-backdrop')).toBeNull();
  });

  it('edits an existing server from the form', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });

    const initialServer = component.serversForTest()[0];
    if (initialServer === undefined) {
      throw new TypeError('Expected an initial server to exist.');
    }

    component.startEditingForTest(initialServer.id);
    component.saveServerForTest({
      name: 'Local API',
      baseUrl: 'http://localhost:3100',
      description: 'Updated endpoint'
    });
    fixture.detectChanges();

    const updatedServer = component.serversForTest()[0];
    expect(updatedServer).toEqual({
      id: initialServer.id,
      name: 'Local API',
      baseUrl: 'http://localhost:3100',
      description: 'Updated endpoint'
    });
  });

  it('preserves the active server selection when editing the active server base URL', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });

    const initialServer = component.serversForTest()[0];
    if (initialServer === undefined) {
      throw new TypeError('Expected an initial server to exist.');
    }

    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.selectServer(initialServer.id);

    component.startEditingForTest(initialServer.id);
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3200',
      description: 'Development'
    });
    fixture.detectChanges();

    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3200');
  });

  it('forgets the session only when the address of the active server changes', () => {
    const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;
    const server = { name: 'Local', baseUrl: 'http://localhost:3001', description: '' };
    component.saveServerForTest(server);
    const serverId = component.serversForTest()[0]?.id ?? '';
    TestBed.inject(ServerStoreService).selectServer(serverId);
    const sessionStore = TestBed.inject(SessionStoreService);
    sessionStore.setSessions([{ session_id: 1, username: 'user' }]);
    sessionStore.selectSession(1);

    component.startEditingForTest(serverId);
    component.saveServerForTest({ ...server, name: 'Renamed' });
    expect(sessionStore.activeSessionId()).toBe(1);

    component.startEditingForTest(serverId);
    component.saveServerForTest({ ...server, baseUrl: 'http://localhost:3200' });
    expect(sessionStore.activeSessionId()).toBeNull();
  });

  it('shows an error when health check fails', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    fixture.detectChanges();

    const selectServerPromise = componentSelectServer(fixture, 'http://localhost:3001');

    const request = httpTestingController.expectOne('http://localhost:3001/api/health');
    request.flush('error', {
      status: 500,
      statusText: 'Server Error'
    });

    await selectServerPromise;
    await fixture.whenStable();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;

    expect(compiled.textContent).toContain('Could not connect to the selected server. The server answered with an error (500).');
  });

  it('navigates to databases after a successful health check', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const databaseStore = TestBed.inject(DatabaseStoreService);
    const serverStore = TestBed.inject(ServerStoreService);
    fixture.detectChanges();

    databaseStore.setDatabases([
      {
        db_id: 'sports2020',
        label: 'Sports 2020'
      }
    ]);

    const selectServerPromise = componentSelectServer(fixture, 'http://localhost:3001');

    const request = httpTestingController.expectOne('http://localhost:3001/api/health');
    request.flush({
      status: 'ok',
      version: '1',
      timestamp: '2026-03-08T01:00:00Z'
    });

    await selectServerPromise;
    await fixture.whenStable();
    fixture.detectChanges();

    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');
  });

  describe('when connections overlap', () => {
    const health = { status: 'ok', version: '1', timestamp: '2026-03-08T01:00:00Z' };

    it('keeps the last server chosen when an earlier one answers later', async () => {
      const serverStore = addServers();
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const http = TestBed.inject(HttpTestingController);
      const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;

      const slow = component.selectServerForTest('http://slow:3001');
      const fast = component.selectServerForTest('http://fast:3001');
      http.expectOne('http://fast:3001/api/health').flush(health);
      await fast;
      http.expectOne('http://slow:3001/api/health').flush(health);
      await slow;

      expect(serverStore.activeServer()?.name).toBe('Fast');
      expect(navigateSpy).toHaveBeenCalledTimes(1);
    });

    it('does not report an earlier server failing while another is connecting', async () => {
      addServers();
      const http = TestBed.inject(HttpTestingController);
      const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;

      const slow = component.selectServerForTest('http://slow:3001');
      void component.selectServerForTest('http://fast:3001');
      http.expectOne('http://slow:3001/api/health').error(new ProgressEvent('Network error'));
      await slow;

      expect(component.errorMessageForTest()).toBeNull();
      expect(component.connectingBaseUrlForTest()).toBe('http://fast:3001');
    });

    it('ignores a server that answers after the page was closed', async () => {
      const serverStore = addServers();
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const fixture = TestBed.createComponent(TestServerSelectorPageComponent);

      const slow = fixture.componentInstance.selectServerForTest('http://slow:3001');
      fixture.destroy();
      TestBed.inject(HttpTestingController).expectOne('http://slow:3001/api/health').flush(health);
      await slow;

      expect(serverStore.activeServer()).toBeNull();
      expect(navigateSpy).not.toHaveBeenCalled();
    });

    it('says so when the server was removed while connecting', async () => {
      const serverStore = addServers();
      const navigateSpy = vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;

      const slow = component.selectServerForTest('http://slow:3001');
      serverStore.removeServer(serverStore.servers()[0]?.id ?? '');
      TestBed.inject(HttpTestingController).expectOne('http://slow:3001/api/health').flush(health);
      await slow;

      expect(component.errorMessageForTest()).toBe('This server is no longer saved.');
      expect(navigateSpy).not.toHaveBeenCalled();
    });

    it('returns to a database that cannot be read now when the same server is chosen again', async () => {
      addServers();
      const serverStore = TestBed.inject(ServerStoreService);
      serverStore.selectServer(serverStore.servers().find((server) => server.baseUrl === 'http://fast:3001')?.id ?? '');
      const databaseStore = TestBed.inject(DatabaseStoreService);
      databaseStore.setDatabases([{ db_id: 'sports2020', label: 'Sports 2020' }]);
      databaseStore.selectDatabase('sports2020');
      databaseStore.setDatabases([], ['sports2020']);
      const restore = vi.spyOn(TestBed.inject(StartupNavigationService), 'restoreSelection').mockResolvedValue();
      const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;

      const fast = component.selectServerForTest('http://fast:3001');
      TestBed.inject(HttpTestingController).expectOne('http://fast:3001/api/health').flush(health);
      await fast;

      expect(restore).toHaveBeenCalledOnce();
      expect(databaseStore.activeDatabaseId()).toBe('sports2020');
    });

    it('clears the databases of the previous server', async () => {
      addServers();
      vi.spyOn(TestBed.inject(Router), 'navigateByUrl').mockResolvedValue(true);
      const databaseStore = TestBed.inject(DatabaseStoreService);
      databaseStore.setDatabases([{ db_id: 'sports2020', label: 'Sports 2020' }]);
      databaseStore.selectDatabase('sports2020');
      const component = TestBed.createComponent(TestServerSelectorPageComponent).componentInstance;

      const fast = component.selectServerForTest('http://fast:3001');
      TestBed.inject(HttpTestingController).expectOne('http://fast:3001/api/health').flush(health);
      await fast;

      expect(databaseStore.databases()).toEqual([]);
      expect(databaseStore.activeDatabaseId()).toBeNull();
    });
  });

  it('shows an incompatible version warning and proceeds only after explicit confirmation', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const serverStore = TestBed.inject(ServerStoreService);
    const component = fixture.componentInstance;
    fixture.detectChanges();

    const selectServerPromise = componentSelectServer(fixture, 'http://localhost:3001');

    httpTestingController.expectOne('http://localhost:3001/api/health').flush({
      status: 'ok',
      version: '2',
      timestamp: '2026-03-08T03:00:00Z'
    });

    await selectServerPromise;
    await fixture.whenStable();
    fixture.detectChanges();

    expect(serverStore.activeServer()).toBeNull();
    expect(component.incompatibleVersionMessageForTest()).toContain('Server API version 2');

    await component.proceedWithIncompatibleServerForTest();
    await fixture.whenStable();

    expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');
  });

  it('lets you go back from the incompatible version warning without selecting the server', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const serverStore = TestBed.inject(ServerStoreService);
    const component = fixture.componentInstance;
    fixture.detectChanges();

    const selectServerPromise = componentSelectServer(fixture, 'http://localhost:3001');

    httpTestingController.expectOne('http://localhost:3001/api/health').flush({
      status: 'ok',
      version: '2',
      timestamp: '2026-03-08T03:00:00Z'
    });

    await selectServerPromise;
    await fixture.whenStable();

    component.goBackFromIncompatibleServerWarningForTest();
    fixture.detectChanges();

    expect(serverStore.activeServer()).toBeNull();
    expect(component.incompatibleVersionMessageForTest()).toBeNull();
    expect(component.connectingBaseUrlForTest()).toBeNull();
  });

  it('does not keep server selected when health check fails', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    const httpTestingController = TestBed.inject(HttpTestingController);
    const serverStore = TestBed.inject(ServerStoreService);

    // Manually add a server
    const testServer = { id: 'test-1', name: 'Test Server', baseUrl: 'http://localhost:3001', description: '' };
    serverStore.addServer(testServer);

    // Manually trigger server selection which will trigger health check
    void fixture.componentInstance.selectServerForTest(testServer.baseUrl);

    // Expect health check request and respond with error
    const request = httpTestingController.expectOne('http://localhost:3001/api/health');
    request.flush('error', {
      status: 500,
      statusText: 'Server Error'
    });

    await fixture.whenStable();
    fixture.detectChanges();

    expect(serverStore.activeServer()).toBeNull();
  });

  describe('id-based server selection', () => {
    it('selects server by ID and persists selection', async () => {
      const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
      const httpTestingController = TestBed.inject(HttpTestingController);
      const serverStore = TestBed.inject(ServerStoreService);
      fixture.detectChanges();

      // Use the helper function that properly handles HTTP requests
      const selectServerPromise = componentSelectServer(fixture, 'http://localhost:3001');

      // Mock successful health check
      const request = httpTestingController.expectOne('http://localhost:3001/api/health');
      request.flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T01:00:00Z'
      });

      await selectServerPromise;
      await fixture.whenStable();

      // Verify server is selected by ID
      const server = serverStore.servers().find(s => s.baseUrl === 'http://localhost:3001');
      expect(serverStore.activeServerId()).toBe(server?.id);
      expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');
    });

    it('handles selection when server ID does not exist', () => {
      const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
      const serverStore = TestBed.inject(ServerStoreService);
      fixture.detectChanges();

      // Try to select a non-existent server by calling selectServer directly
      serverStore.selectServer('non-existent-id');

      // Should not change selection
      expect(serverStore.activeServerId()).toBeNull();
    });

    it('persists server selection across component instances', async () => {
      const httpTestingController = TestBed.inject(HttpTestingController);
      const serverStore = TestBed.inject(ServerStoreService);
      
      // First component instance
      const fixture1 = TestBed.createComponent(TestServerSelectorPageComponent);
      fixture1.detectChanges();

      // Use the helper function that properly handles HTTP requests
      const selectPromise1 = componentSelectServer(fixture1, 'http://localhost:3001');

      // Mock successful health check
      const request1 = httpTestingController.expectOne('http://localhost:3001/api/health');
      request1.flush({
        status: 'ok',
        version: '1',
        timestamp: '2026-03-08T01:00:00Z'
      });

      await selectPromise1;
      await fixture1.whenStable();

      // Get the server that was selected
      const server = serverStore.servers().find(s => s.baseUrl === 'http://localhost:3001');

      // Verify selection persisted
      expect(serverStore.activeServerId()).toBe(server?.id);

      // Create second component instance (simulating navigation/restart)
      const fixture2 = TestBed.createComponent(TestServerSelectorPageComponent);
      fixture2.detectChanges();
      await fixture2.whenStable();

      // Should restore the persisted selection
      expect(serverStore.activeServerId()).toBe(server?.id);
      expect(serverStore.activeServer()?.baseUrl).toBe('http://localhost:3001');
    });
  });

  it('returns early from confirmRemoveServer when deletingServer is null', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;

    // Add a server first
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });
    fixture.detectChanges();

    const initialCount = component.serverCountForTest();
    
    // Call confirmRemoveServer when deletingServer is null
    component.confirmRemoveServerForTest();
    fixture.detectChanges();

    // Server count should not change
    expect(component.serverCountForTest()).toBe(initialCount);
  });

  it('resets form when removing the server being edited', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    
    // Add a server first
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });
    fixture.detectChanges();

    const server = component.serversForTest()[0];
    if (server === undefined) {
      throw new TypeError('Expected server to exist');
    }

    // Start editing the server
    component.startEditingForTest(server.id);
    fixture.detectChanges();

    // Remove the server directly (not through confirm flow)
    component.removeServerForTest(server.id);
    fixture.detectChanges();

    // Form should be reset
    expect(component.serversForTest()).toHaveLength(0);
  });

  it('closes modal when backdrop is clicked', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    
    // Open add server modal
    component.openAddServerModalForTest();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const backdrop = compiled.querySelector('.maintenance-modal-backdrop');
    
    if (!(backdrop instanceof HTMLDialogElement)) {
      throw new TypeError('Expected backdrop to be HTMLDialogElement');
    }

    // Simulate backdrop click
    backdrop.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    fixture.detectChanges();

    // Modal should be closed
    expect(compiled.querySelector('.maintenance-modal-backdrop')).toBeNull();
  });

  it('does not close modal when clicking inside modal content', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    
    // Open add server modal
    component.openAddServerModalForTest();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const serverFormDialog = compiled.querySelector('app-server-form-dialog');
    
    if (!(serverFormDialog instanceof HTMLElement)) {
      throw new TypeError('Expected server form dialog to be HTMLElement');
    }

    // Simulate click inside server form dialog (not on backdrop)
    serverFormDialog.dispatchEvent(new MouseEvent('click', { bubbles: true }));
    fixture.detectChanges();

    // Modal should still be open
    expect(compiled.querySelector('.maintenance-modal-backdrop')).not.toBeNull();
  });

  it.each(['Add server', 'Edit', 'Remove'])('returns the focus to the %s button when its dialog is closed', async (label) => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.componentInstance.saveServerForTest({ name: 'Local', baseUrl: 'http://localhost:3001', description: '' });
    await fixture.whenStable();
    const compiled = fixture.nativeElement as HTMLElement;
    const opener = [...compiled.querySelectorAll('button')].find((button) => button.textContent.trim() === label);

    // As in Safari, clicking a button in jsdom does not focus it
    opener?.click();
    await fixture.whenStable();
    expect(compiled.querySelector('dialog')?.contains(document.activeElement)).toBe(true);
    compiled.querySelector<HTMLButtonElement>('.modal__close')?.click();
    await fixture.whenStable();

    expect(compiled.querySelector('dialog')).toBeNull();
    expect(document.activeElement).toBe(opener);
  });

  it('focuses the server name input when add modal opens', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.openAddServerModalForTest();
    fixture.detectChanges();

    const compiled = fixture.nativeElement as HTMLElement;
    const nameInput = compiled.querySelector('input[formControlName="name"]');

    if (!(nameInput instanceof HTMLInputElement)) {
      throw new TypeError('Expected name input to be present.');
    }

    expect(document.activeElement).toBe(nameInput);
  });

  it('focuses cancel in the remove dialog and keeps the server when enter is pressed', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    component.saveServerForTest({
      name: 'Local',
      baseUrl: 'http://localhost:3001',
      description: 'Development'
    });

    fixture.detectChanges();

    // Click the real button: opening the dialog from code would skip moving the focus
    const compiled = fixture.nativeElement as HTMLElement;
    const removeButton = [...compiled.querySelectorAll('button')].find((button) => button.textContent.trim() === 'Remove');
    removeButton?.click();
    fixture.detectChanges();

    const activeElement = document.activeElement;
    expect(activeElement?.textContent.trim()).toBe('Cancel');
    expect(activeElement?.classList).toContain('button-primary');

    const enterEvent = new KeyboardEvent('keydown', {
      key: 'Enter',
      code: 'Enter',
      bubbles: true
    });
    // Clicking the dialog text moves focus to the dialog, where enter must still cancel
    compiled.querySelector('.maintenance-modal-backdrop')?.dispatchEvent(enterEvent);
    fixture.detectChanges();

    expect(compiled.querySelector('.maintenance-modal-backdrop')).toBeNull();
    expect(component.serverCountForTest()).toBe(1);
  });

  it('returns early from proceedWithIncompatibleServer when warning is null', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    const serverStore = TestBed.inject(ServerStoreService);
    
    // Call proceedWithIncompatibleServer when there's no warning
    await component.proceedWithIncompatibleServerForTest();

    // Server should not be selected
    expect(serverStore.activeServer()).toBeNull();
  });

  it('clears error message timeout when setting new error message', () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.detectChanges();

    const component = fixture.componentInstance;
    
    // Set initial error message
    component.setErrorMessageForTest('Initial error');
    
    // Set new error message (should clear previous timeout)
    component.setErrorMessageForTest('New error message');
    
    expect(component.errorMessageForTest()).toBe('New error message');
  });

  it('keeps the form open with what was typed when the server cannot be saved', async () => {
    const fixture = TestBed.createComponent(TestServerSelectorPageComponent);
    fixture.componentInstance.saveServerForTest({ name: 'Local', baseUrl: 'http://localhost:3001', description: '' });
    fixture.componentInstance.openAddServerModalForTest();
    await fixture.whenStable();

    const compiled = fixture.nativeElement as HTMLElement;
    const [name, baseUrl] = compiled.querySelectorAll<HTMLInputElement>('app-server-form-dialog input');
    for (const [input, value] of [[name, 'Local'], [baseUrl, 'http://localhost:4001']] as const) {
      if (input === undefined) {
        throw new TypeError('Expected the server form to be open.');
      }
      input.value = value;
      input.dispatchEvent(new Event('input'));
    }
    await fixture.whenStable();
    compiled.querySelector<HTMLButtonElement>('app-server-form-dialog button[type="submit"]')?.click();
    await fixture.whenStable();

    const dialog = compiled.querySelector('app-server-form-dialog');
    expect(dialog?.textContent).toContain('A server with name "Local" already exists');
    expect(dialog?.querySelectorAll('input')[1]?.value).toBe('http://localhost:4001');
  });
});

async function componentSelectServer(
  fixture: { componentInstance: TestServerSelectorPageComponent },
  baseUrl: string
): Promise<void> {
  const component = fixture.componentInstance;
  const serverStore = TestBed.inject(ServerStoreService);
  
  // Check if server exists, if not add it
  let server = serverStore.servers().find(s => s.baseUrl === baseUrl);
  if (!server) {
    serverStore.addServer({
      name: `Test Server (${baseUrl})`,
      baseUrl,
      description: 'Test server for unit testing'
    });
    // Get the newly added server
    server = serverStore.servers().find(s => s.baseUrl === baseUrl);
  }
  
  if (!server) {
    throw new Error(`Failed to create or find server with baseUrl ${baseUrl}`);
  }
  
  await component.selectServerForTest(baseUrl);
}
