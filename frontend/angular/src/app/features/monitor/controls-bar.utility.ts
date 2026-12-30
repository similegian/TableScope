import type { AutoRefreshIntervalSeconds } from '../../core/preferences-store.service';

export function formatSessionLabel(sessionId: number, username: string): string {
  return `${String(sessionId)} · ${username.trim() === '' ? 'unknown user' : username}`;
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
