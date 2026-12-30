import { TestBed } from '@angular/core/testing';

import { PersistenceService } from './persistence.service';

const KEY = 'tablescope.example';

describe('PersistenceService', () => {
  let service: PersistenceService;

  beforeEach(() => {
    globalThis.localStorage.clear();
    service = TestBed.inject(PersistenceService);
  });

  it('returns what was written, and null for a missing or removed key', () => {
    expect(service.read(KEY)).toBeNull();

    service.write(KEY, { enabled: true, count: 2 });
    expect(service.read(KEY)).toEqual({ enabled: true, count: 2 });

    service.write(KEY, null);
    expect(service.read(KEY)).toBeNull();
    expect(globalThis.localStorage.getItem(KEY)).toBeNull();
    expect(service.showSaveWarning()).toBe(false);
  });

  it('records the version of the saved format, and keeps one that is already there', () => {
    expect(globalThis.localStorage.getItem('tablescope.storageVersion')).toBe('1');

    globalThis.localStorage.setItem('tablescope.storageVersion', '2');
    TestBed.resetTestingModule();
    TestBed.inject(PersistenceService);
    expect(globalThis.localStorage.getItem('tablescope.storageVersion')).toBe('2');
  });

  it('starts without a warning when the browser blocks storage', () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const storage = vi.spyOn(globalThis, 'localStorage', 'get').mockImplementation(() => {
      throw new DOMException('Access denied', 'SecurityError');
    });

    try {
      TestBed.resetTestingModule();
      expect(TestBed.inject(PersistenceService).showSaveWarning()).toBe(false);
    } finally {
      storage.mockRestore();
    }
  });

  it('returns null for damaged data', () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    globalThis.localStorage.setItem(KEY, '{ damaged');

    expect(service.read(KEY)).toBeNull();
  });

  it('warns once the browser blocks saving, until the warning is dismissed', () => {
    vi.spyOn(console, 'warn').mockImplementation(() => {});
    const storage = vi.spyOn(globalThis, 'localStorage', 'get').mockImplementation(() => {
      throw new DOMException('Access denied', 'SecurityError');
    });

    try {
      expect(service.read(KEY)).toBeNull();
      expect(service.showSaveWarning()).toBe(false);
      service.write(KEY, 1);
      expect(service.showSaveWarning()).toBe(true);

      service.dismissSaveWarning();
      service.write(KEY, null);
      expect(service.showSaveWarning()).toBe(false);
    } finally {
      storage.mockRestore();
    }
  });
});
