import { Injectable, computed, signal } from '@angular/core';

import { persistedSignal } from './persisted-signal.utility';

export interface SessionEntry {
  session_id: number;
  // Blank if the server does not know it
  username: string;
  pid?: number;
  client_type?: string;
  client_address?: string;
  started_at?: string;
}

// Databases give the number of an ended session to a new one, so the start tells them apart. Null if it is unknown
export interface SelectedSession {
  session_id: number;
  started_at: string | null;
}

function parseSelectedSession(stored: unknown): SelectedSession | null {
  // Earlier versions saved only the number
  const { session_id, started_at } = (typeof stored === 'object' && stored !== null ? stored : { session_id: stored }) as Partial<
    Record<keyof SelectedSession, unknown>
  >;
  return typeof session_id === 'number' && Number.isInteger(session_id)
    ? { session_id, started_at: typeof started_at === 'string' ? started_at : null }
    : null;
}

function isSameSession(selected: SelectedSession, session: SessionEntry): boolean {
  const startedAt = session.started_at ?? null;
  return selected.session_id === session.session_id
    && (selected.started_at === null || startedAt === null || selected.started_at === startedAt);
}

@Injectable({
  providedIn: 'root'
})
export class SessionStoreService {
  private readonly sessionsState = signal<SessionEntry[]>([]);
  private readonly selectedState = persistedSignal('tablescope.lastSession', parseSelectedSession);
  private readonly selectionVersionState = signal(0);

  public readonly sessions = this.sessionsState.asReadonly();
  // Null means all sessions. Remembers the start of the session, even if a later list leaves it out
  public readonly selectedSession = this.selectedState.value;
  public readonly activeSessionId = computed(() => this.selectedState.value()?.session_id ?? null);
  public readonly activeSession = computed(() => {
    const selected = this.selectedState.value();
    return selected === null ? null : this.sessionsState().find((session) => isSameSession(selected, session)) ?? null;
  });
  public readonly selectionVersion = this.selectionVersionState.asReadonly();

  // Returns to all sessions if the active one is not in the list, also when a new session has its number
  public setSessions(sessions: SessionEntry[]): void {
    this.sessionsState.set(sessions);
    this.select(this.activeSession());
  }

  // Ignores a session that is not in the list
  public selectSession(sessionId: number | null): void {
    const session = this.sessionsState().find((entry) => entry.session_id === sessionId);
    if (sessionId === null || session !== undefined) {
      this.select(session ?? null);
    }
  }

  public clearSessions(): void {
    this.setSessions([]);
  }

  private select(session: SessionEntry | null): void {
    const previous = this.selectedState.value();
    if (session === null ? previous === null : previous !== null && isSameSession(previous, session)) {
      if (session?.started_at !== undefined && previous?.started_at === null) {
        this.selectedState.set({ ...previous, started_at: session.started_at });
      }
      return;
    }

    this.selectedState.set(session === null ? null : { session_id: session.session_id, started_at: session.started_at ?? null });
    this.selectionVersionState.update((version) => version + 1);
  }
}
