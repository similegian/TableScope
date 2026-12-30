import type { SessionsResponse } from './api.service';
import type { SessionEntry } from './session-store.service';

// Skips entries without a usable number. A username can be missing, as the database does not always know it
export function getSessionsFromResponse(response: SessionsResponse): SessionEntry[] {
  const entries: unknown[] = Array.isArray(response.sessions) ? response.sessions : [];
  return entries
    .filter((entry): entry is SessionEntry => {
      const id = (entry as Partial<SessionEntry> | null)?.session_id;
      return typeof id === 'number' && Number.isInteger(id) && id >= 0;
    })
    .map((session) => ({ ...session, username: typeof session.username === 'string' ? session.username : '' }));
}
