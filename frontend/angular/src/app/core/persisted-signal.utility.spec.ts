import { TestBed } from '@angular/core/testing';

import { persistedSignal, type PersistedSignal } from './persisted-signal.utility';

function savedJson(): string | null {
  return globalThis.localStorage.getItem('tablescope.example');
}

function createSignal(): PersistedSignal<number | null> {
  return TestBed.runInInjectionContext(() =>
    persistedSignal('tablescope.example', (stored) => (typeof stored === 'number' ? stored : null))
  );
}

describe('persistedSignal', () => {
  beforeEach(() => {
    globalThis.localStorage.clear();
  });

  it('starts with the saved value', () => {
    globalThis.localStorage.setItem('tablescope.example', '7');
    expect(createSignal().value()).toBe(7);
  });

  it.each([null, '"text"', '{ damaged'])('lets parse replace what is missing or damaged: %s', (saved) => {
    if (saved !== null) {
      globalThis.localStorage.setItem('tablescope.example', saved);
    }
    expect(createSignal().value()).toBeNull();
  });

  it('saves every change and removes the key for null', () => {
    const example = createSignal();

    example.set(8);
    expect(example.value()).toBe(8);
    expect(savedJson()).toBe('8');

    example.set(null);
    expect(example.value()).toBeNull();
    expect(savedJson()).toBeNull();
  });
});
