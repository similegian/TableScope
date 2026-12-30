import type { AutoRefreshIntervalSeconds } from '../../core/preferences-store.service';
import type { SessionEntry } from '../../core/session-store.service';

export function formatSessionLabel({ session_id, username, client_address }: SessionEntry): string {
  const user = username.trim() === '' ? 'unknown user' : username;
  // Tells apart sessions that share a user name
  return [String(session_id), user, client_address].filter(Boolean).join(' · ');
}

export function getAutoRefreshLabel(intervalSeconds: AutoRefreshIntervalSeconds, secondsUntilRefresh: number | null): string {
  if (intervalSeconds === 0) {
    return 'Auto-refresh off';
  }

  if (secondsUntilRefresh === null) {
    return `Auto-refresh every ${String(intervalSeconds)}s`;
  }

  return `Auto-refresh every ${String(intervalSeconds)}s · next in ${String(secondsUntilRefresh)}s`;
}
