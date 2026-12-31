import { TestBed } from '@angular/core/testing';

import { SessionStoreService } from './session-store.service';

const app = { session_id: 8, username: 'app' };
const batch = { session_id: 15, username: 'batch' };

function savedSession(): unknown {
  return JSON.parse(globalThis.localStorage.getItem('tablescope.lastSession') ?? 'null');
}

function restart(): SessionStoreService {
  TestBed.resetTestingModule();
  return TestBed.inject(SessionStoreService);
}

describe('SessionStoreService', () => {
  let store: SessionStoreService;

  beforeEach(() => {
    globalThis.localStorage.clear();
    store = TestBed.inject(SessionStoreService);
    store.setSessions([app, batch]);
  });

  it('selects a session and saves it, and returns to all sessions', () => {
    store.selectSession(8);
    expect(store.activeSession()).toEqual(app);
    expect(savedSession()).toEqual({ session_id: 8, started_at: null });

    store.selectSession(null);
    expect(store.activeSession()).toBeNull();
    expect(savedSession()).toBeNull();
  });

  it('ignores a session that is not in the list', () => {
    store.selectSession(8);
    store.selectSession(999);

    expect(store.activeSessionId()).toBe(8);
  });

  it('keeps the active session only while it is in the list', () => {
    store.selectSession(8);
    store.setSessions([app]);
    expect(store.activeSessionId()).toBe(8);

    store.setSessions([batch]);
    expect(store.activeSessionId()).toBeNull();
    expect(savedSession()).toBeNull();
  });

  describe('when the database gives the number of an ended session to a new one', () => {
    const first = { session_id: 8, username: 'app', started_at: '2026-03-08T07:00:00Z' };
    const second = { session_id: 8, username: 'someone-else', started_at: '2026-03-08T07:30:00Z' };

    beforeEach(() => {
      store.setSessions([first, batch]);
      store.selectSession(8);
    });

    it('returns to all sessions', () => {
      const version = store.selectionVersion();
      store.setSessions([first]);
      expect(store.activeSession()).toEqual(first);
      expect(store.selectionVersion()).toBe(version);

      store.setSessions([second]);
      expect(store.activeSessionId()).toBeNull();
      expect(store.selectionVersion()).toBe(version + 1);
    });

    it('tells apart sessions that started in the same second', () => {
      store.setSessions([{ ...first, started_at: '2026-03-08T07:00:00.120Z' }]);
      store.selectSession(8);

      store.setSessions([{ ...second, started_at: '2026-03-08T07:00:00.870Z' }]);
      expect(store.activeSessionId()).toBeNull();
    });

    it('also notices after a restart of the app', () => {
      const same = restart();
      same.setSessions([first]);
      expect(same.activeSession()).toEqual(first);

      const reused = restart();
      reused.setSessions([second]);
      expect(reused.activeSessionId()).toBeNull();
    });

    it('learns the start of a session that was saved without it', () => {
      globalThis.localStorage.setItem('tablescope.lastSession', '8');
      const restored = restart();
      restored.setSessions([first]);
      expect(restored.activeSession()).toEqual(first);

      restored.setSessions([second]);
      expect(restored.activeSessionId()).toBeNull();
    });
  });

  it('forgets everything when cleared', () => {
    store.selectSession(8);
    store.clearSessions();

    expect([store.sessions(), store.activeSessionId(), savedSession()]).toEqual([[], null, null]);
  });

  it('counts only real changes of the selection', () => {
    store.selectSession(8);
    const version = store.selectionVersion();
    store.selectSession(8);
    store.selectSession(999);
    expect(store.selectionVersion()).toBe(version);

    store.selectSession(null);
    expect(store.selectionVersion()).toBe(version + 1);
  });

  it.each([
    ['{"session_id":8,"started_at":null}', 8],
    ['{"session_id":8}', 8],
    ['{"session_id":"8"}', null],
    ['8', 8],
    ['"8"', null],
    ['8.5', null]
  ])('restores a saved session only if its id is a whole number: %s', (saved, expected) => {
    globalThis.localStorage.setItem('tablescope.lastSession', saved);
    TestBed.resetTestingModule();

    expect(TestBed.inject(SessionStoreService).activeSessionId()).toBe(expected);
  });
});
