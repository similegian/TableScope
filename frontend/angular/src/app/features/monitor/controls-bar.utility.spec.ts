import { formatSessionLabel, getAutoRefreshLabel } from './controls-bar.utility';

describe('ControlsBar Utility Functions', () => {
  describe('formatSessionLabel', () => {
    it('formats session label correctly', () => {
      expect(formatSessionLabel({ session_id: 123, username: 'testuser' })).toBe('123 · testuser');
      expect(formatSessionLabel({ session_id: 1, username: 'user' })).toBe('1 · user');
      expect(formatSessionLabel({ session_id: 0, username: 'system' })).toBe('0 · system');
      expect(formatSessionLabel({ session_id: 999_999, username: 'longusername' })).toBe('999999 · longusername');
      expect(formatSessionLabel({ session_id: 5, username: '' })).toBe('5 · unknown user');
    });

    it('adds the address of the client if the server knows it', () => {
      expect(formatSessionLabel({ session_id: 8, username: 'appuser', client_address: '192.168.1.20' })).toBe('8 · appuser · 192.168.1.20');
      expect(formatSessionLabel({ session_id: 8, username: '', client_address: '192.168.1.20' })).toBe('8 · unknown user · 192.168.1.20');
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
