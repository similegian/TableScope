import { TestBed } from '@angular/core/testing';

import { ServerStoreService, type ServerDraft } from './server-store.service';

function draft(name: string, baseUrl: string): ServerDraft {
  return { name, baseUrl, description: '' };
}

function saved(key: string): unknown {
  return JSON.parse(globalThis.localStorage.getItem(key) ?? 'null');
}

describe('ServerStoreService', () => {
  let store: ServerStoreService;

  function idOf(name: string): string {
    const server = store.servers().find((entry) => entry.name === name);
    if (server === undefined) {
      throw new TypeError(`There is no server "${name}".`);
    }
    return server.id;
  }

  beforeEach(() => {
    globalThis.localStorage.clear();
    store = TestBed.inject(ServerStoreService);
  });

  describe('adding and changing servers', () => {
    beforeEach(() => {
      store.addServer(draft('First', 'http://first:3001'));
      store.addServer(draft('Second', 'http://second:3001'));
    });

    it('saves added servers, each with its own id, and selects none', () => {
      expect(store.servers().map((server) => server.name)).toEqual(['First', 'Second']);
      expect(idOf('First')).toMatch(/^[\da-f]{32}$/);
      expect(idOf('First')).not.toBe(idOf('Second'));
      expect(saved('tablescope.servers')).toEqual(store.servers());
      expect(store.activeServer()).toBeNull();
    });

    it('changes a server in place', () => {
      const id = idOf('First');
      expect(store.updateServer(id, { name: 'Renamed', baseUrl: 'https://new', description: 'New' })).toBeNull();

      expect(store.servers()[0]).toEqual({ id, name: 'Renamed', baseUrl: 'https://new', description: 'New' });
      expect(saved('tablescope.servers')).toEqual(store.servers());
    });

    it('accepts a change that keeps the name and URL', () => {
      const change = { ...draft('First', 'http://first:3001'), description: 'New' };
      expect(store.updateServer(idOf('First'), change)).toBeNull();
      expect(store.servers()[0]?.description).toBe('New');
    });

    it('trims the name and removes a trailing slash from the URL', () => {
      expect(store.addServer(draft('  Third  ', 'http://third:3001/api/'))).toBeNull();
      expect(store.servers()[2]).toMatchObject({ name: 'Third', baseUrl: 'http://third:3001/api' });
    });

    it.each(['http://localhost:3001', 'https://db.example.co.uk:8080', 'http://192.168.1.1:3000', 'https://[::1]:3000'])(
      'accepts %s',
      (baseUrl) => {
        expect(store.addServer(draft('Third', baseUrl))).toBeNull();
        expect(store.servers()[2]?.baseUrl).toBe(baseUrl);
      }
    );

    it.each([
      ['an empty name', draft('  ', 'http://third:3001'), 'Server name cannot be empty'],
      ['no URL', draft('Third', ''), 'Server baseUrl must be a valid HTTP or HTTPS URL'],
      ['an invalid URL', draft('Third', 'third'), 'Server baseUrl must be a valid HTTP or HTTPS URL'],
      ['another protocol', draft('Third', 'javascript:alert(1)'), 'Server baseUrl must be a valid HTTP or HTTPS URL'],
      ['a query', draft('Third', 'http://third:3001/web?a=1'), 'Server baseUrl must end before any "?" or "#"'],
      ['a fragment', draft('Third', 'http://third:3001/#/monitor'), 'Server baseUrl must end before any "?" or "#"'],
      ['a name in use', draft('second', 'http://third:3001'), 'A server with name "second" already exists'],
      ['a URL in use', draft('Third', 'http://second:3001/'), 'A server with URL "http://second:3001" already exists']
    ])('explains why it refuses %s and changes nothing', (_case, refused, problem) => {
      const before = store.servers();

      expect(store.addServer(refused)).toBe(problem);
      expect(store.updateServer(idOf('First'), refused)).toBe(problem);
      expect(store.servers()).toEqual(before);
    });

    it('refuses to change a server that is gone', () => {
      expect(store.updateServer('missing', draft('Third', 'http://third:3001'))).toBe('This server is no longer saved.');
      expect(store.servers()).toHaveLength(2);
    });

    it('removes a server', () => {
      store.removeServer(idOf('First'));

      expect(store.servers().map((server) => server.name)).toEqual(['Second']);
      expect(saved('tablescope.servers')).toEqual(store.servers());
    });
  });

  describe('selection', () => {
    beforeEach(() => {
      store.addServer(draft('First', 'http://first:3001'));
      store.addServer(draft('Second', 'http://second:3001'));
      store.selectServer(idOf('First'));
    });

    it('selects a server and saves it', () => {
      expect(store.selectServer(idOf('Second'))).toBe(true);

      expect(store.activeServer()?.name).toBe('Second');
      expect(saved('tablescope.lastServerId')).toBe(idOf('Second'));
    });

    it('refuses a server that is not saved and keeps the current one', () => {
      expect(store.selectServer('missing')).toBe(false);
      expect(store.activeServer()?.name).toBe('First');
    });

    it('forgets the active server when it is removed', () => {
      store.removeServer(idOf('Second'));
      expect(store.activeServer()?.name).toBe('First');

      store.removeServer(idOf('First'));
      expect(store.activeServerId()).toBeNull();
      expect(saved('tablescope.lastServerId')).toBeNull();
    });

    it('counts a change only when the data on screen comes from somewhere else', () => {
      const version = store.selectionVersion();
      store.selectServer(idOf('First'));
      store.updateServer(idOf('First'), draft('Renamed', 'http://first:3001'));
      store.updateServer(idOf('Renamed'), draft('Renamed', 'invalid'));
      store.updateServer(idOf('Second'), draft('Second', 'http://second:4001'));
      expect(store.selectionVersion()).toBe(version);

      store.updateServer(idOf('Renamed'), draft('Renamed', 'http://first:4001'));
      expect(store.selectionVersion()).toBe(version + 1);
      store.selectServer(idOf('Second'));
      expect(store.selectionVersion()).toBe(version + 2);
      store.removeServer(idOf('Second'));
      expect(store.selectionVersion()).toBe(version + 3);
    });

    it('restores the servers and the selection', () => {
      const servers = store.servers();
      TestBed.resetTestingModule();
      const restored = TestBed.inject(ServerStoreService);

      expect(restored.servers()).toEqual(servers);
      expect(restored.activeServer()?.name).toBe('First');
    });
  });

  it('starts without servers when the saved data is damaged', () => {
    globalThis.localStorage.setItem('tablescope.servers', '"text"');
    globalThis.localStorage.setItem('tablescope.lastServerId', '5');
    TestBed.resetTestingModule();
    const restored = TestBed.inject(ServerStoreService);

    expect([restored.servers(), restored.activeServerId()]).toEqual([[], null]);
  });
});
