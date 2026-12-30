import { Injectable, computed, signal } from '@angular/core';

import { parseText, persistedSignal } from './persisted-signal.utility';

export interface ServerEntry {
  id: string;
  name: string;
  baseUrl: string;
  description: string;
}

export type ServerDraft = Omit<ServerEntry, 'id'>;

function isServerEntry(value: unknown): value is ServerEntry {
  if (typeof value !== 'object' || value === null) {
    return false;
  }

  const entry = value as Partial<ServerEntry>;
  return [entry.id, entry.name, entry.baseUrl, entry.description].every((field) => typeof field === 'string');
}

function parseServers(stored: unknown): ServerEntry[] {
  return Array.isArray(stored) ? stored.filter((entry) => isServerEntry(entry)) : [];
}

// Returns the URL without a trailing slash, or null if it is not an HTTP or HTTPS URL. Keeps a query or fragment, so that it can be
// refused with a reason
function normalizeUrl(url: string): string | null {
  try {
    const { protocol, origin, pathname, search, hash } = new URL(url);
    return protocol === 'http:' || protocol === 'https:' ? `${origin}${pathname.replace(/\/$/, '')}${search}${hash}` : null;
  } catch {
    return null;
  }
}

// Not crypto.randomUUID, because browsers offer that only on https and localhost
function createId(): string {
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), (byte) => byte.toString(16).padStart(2, '0')).join('');
}

@Injectable({
  providedIn: 'root'
})
export class ServerStoreService {
  private readonly serversState = persistedSignal<ServerEntry[]>('tablescope.servers', parseServers);
  private readonly activeServerIdState = persistedSignal('tablescope.lastServerId', parseText);
  private readonly selectionVersionState = signal(0);

  public readonly servers = this.serversState.value;
  public readonly activeServerId = this.activeServerIdState.value;
  public readonly activeServer = computed(() => this.servers().find((server) => server.id === this.activeServerId()) ?? null);
  public readonly selectionVersion = this.selectionVersionState.asReadonly();

  // Returns why the server was not added, or null if it was
  public addServer(draft: ServerDraft): string | null {
    return this.saveServer({ ...draft, id: createId() });
  }

  // Returns why the server was not changed, or null if it was
  public updateServer(serverId: string, draft: ServerDraft): string | null {
    const previous = this.servers().find((server) => server.id === serverId);
    if (previous === undefined) {
      return 'This server is no longer saved.';
    }

    const problem = this.saveServer({ ...draft, id: serverId });
    if (serverId === this.activeServerId() && this.activeServer()?.baseUrl !== previous.baseUrl) {
      // The data on screen came from the old address
      this.selectionVersionState.update((version) => version + 1);
    }
    return problem;
  }

  public removeServer(serverId: string): void {
    this.serversState.set(this.servers().filter((server) => server.id !== serverId));
    if (serverId === this.activeServerId()) {
      this.setActiveServerId(null);
    }
  }

  // Returns false if the server is no longer saved
  public selectServer(serverId: string): boolean {
    if (this.servers().every((server) => server.id !== serverId)) {
      return false;
    }

    this.setActiveServerId(serverId);
    return true;
  }

  private setActiveServerId(serverId: string | null): void {
    if (serverId !== this.activeServerId()) {
      this.activeServerIdState.set(serverId);
      this.selectionVersionState.update((version) => version + 1);
    }
  }

  private saveServer({ id, name: enteredName, baseUrl: enteredUrl, description }: ServerEntry): string | null {
    const name = enteredName.trim();
    if (name === '') {
      return 'Server name cannot be empty';
    }

    const baseUrl = normalizeUrl(enteredUrl);
    if (baseUrl === null) {
      return 'Server baseUrl must be a valid HTTP or HTTPS URL';
    }
    // The address of each request is added to the end
    if (/[?#]/.test(baseUrl)) {
      return 'Server baseUrl must end before any "?" or "#"';
    }

    const servers = this.servers();
    const others = servers.filter((server) => server.id !== id);
    if (others.some((server) => server.name.toLowerCase() === name.toLowerCase())) {
      return `A server with name "${name}" already exists`;
    }
    if (others.some((server) => server.baseUrl === baseUrl)) {
      return `A server with URL "${baseUrl}" already exists`;
    }

    const saved: ServerEntry = { id, name, baseUrl, description };
    const isNew = others.length === servers.length;
    this.serversState.set(isNew ? [...servers, saved] : servers.map((server) => (server.id === id ? saved : server)));
    return null;
  }
}
