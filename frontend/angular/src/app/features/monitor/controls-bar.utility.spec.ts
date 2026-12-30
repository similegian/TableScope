import { formatSessionLabel, getAutoRefreshLabel } from './controls-bar.utility';

describe('ControlsBar Utility Functions', () => {
  describe('formatSessionLabel', () => {
    it('formats session label correctly', () => {
      expect(formatSessionLabel(123, 'testuser')).toBe('123 · testuser');
      expect(formatSessionLabel(1, 'user')).toBe('1 · user');
      expect(formatSessionLabel(0, 'system')).toBe('0 · system');
      expect(formatSessionLabel(999_999, 'longusername')).toBe('999999 · longusername');
      expect(formatSessionLabel(5, '')).toBe('5 · unknown user');
    });
  });

  describe('getAutoRefreshLabel', () => {
    it('returns "Auto-refresh off" when interval is 0', () => {
      expect(getAutoRefreshLabel(0, null)).toBe('Auto-refresh off');
      expect(getAutoRefreshLabel(0, 5)).toBe('Auto-refresh off');
      expect(getAutoRefreshLabel(0, 10)).toBe('Auto-refresh off');
    });

    it('returns "Auto-refresh every Xs" when secondsUntilRefresh is null', () => {
      expect(getAutoRefreshLabel(5, null)).toBe('Auto-refresh every 5s');
      expect(getAutoRefreshLabel(10, null)).toBe('Auto-refresh every 10s');
      expect(getAutoRefreshLabel(30, null)).toBe('Auto-refresh every 30s');
    });

    it('returns countdown when secondsUntilRefresh is provided', () => {
      expect(getAutoRefreshLabel(5, 3)).toBe('Auto-refresh every 5s · next in 3s');
      expect(getAutoRefreshLabel(10, 7)).toBe('Auto-refresh every 10s · next in 7s');
      expect(getAutoRefreshLabel(30, 15)).toBe('Auto-refresh every 30s · next in 15s');
      expect(getAutoRefreshLabel(5, 0)).toBe('Auto-refresh every 5s · next in 0s');
    });
  });
});
