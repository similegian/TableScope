import type { SessionsResponse } from './api.service';
import type { SessionEntry } from './session-store.service';

// A username can be missing, as the database does not always know it
export function getSessionsFromResponse(response: SessionsResponse): SessionEntry[] {
  return response.sessions.map((session) => {
    const username: unknown = session.username;
    return { ...session, username: typeof username === 'string' ? username : '' };
  });
}
