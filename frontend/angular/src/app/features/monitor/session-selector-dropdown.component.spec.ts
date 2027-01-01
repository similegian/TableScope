import { TestBed, type ComponentFixture } from '@angular/core/testing';

import { SessionSelectorDropdownComponent } from './session-selector-dropdown.component';

describe('SessionSelectorDropdownComponent', () => {
  let fixture: ComponentFixture<SessionSelectorDropdownComponent>;
  let chosen: (number | null)[];

  function menu(): HTMLSelectElement {
    const element = (fixture.nativeElement as HTMLElement).querySelector('select');
    if (element === null) {
      throw new TypeError('Expected the session menu.');
    }
    return element;
  }

  function labels(): string[] {
    return [...menu().options].map((option) => option.textContent.trim());
  }

  function receive(sessions: { session_id: number; username: string }[]): void {
    fixture.componentRef.setInput('sessions', sessions);
    fixture.detectChanges();
  }

  beforeEach(() => {
    chosen = [];
    fixture = TestBed.createComponent(SessionSelectorDropdownComponent);
    fixture.componentRef.setInput('sessions', [{ session_id: 8, username: 'appuser' }, { session_id: 21, username: 'batch' }]);
    fixture.componentInstance.sessionSelect.subscribe((sessionId) => { chosen.push(sessionId); });
    fixture.detectChanges();
  });

  it('offers all sessions first, then each session with its user', () => {
    expect([...menu().options].map((option) => [option.value, option.textContent.trim()])).toEqual([
      ['', 'All sessions'],
      ['8', '8 · appuser'],
      ['21', '21 · batch']
    ]);
    expect(menu().getAttribute('aria-label')).toBe('Session selector');
  });

  it('shows the selected session', () => {
    expect(menu().value).toBe('');

    fixture.componentRef.setInput('selectedSessionId', 21);
    fixture.detectChanges();
    expect(menu().value).toBe('21');

    fixture.componentRef.setInput('selectedSessionId', null);
    fixture.detectChanges();
    expect(menu().value).toBe('');
  });

  it('shows a selected session that is not in the list, so that the user can leave it', () => {
    fixture.componentRef.setInput('selectedSessionId', 7);
    fixture.detectChanges();
    expect(menu().value).toBe('7');
    expect(menu().selectedOptions[0]?.textContent.trim()).toBe('7 · not checked');

    menu().value = '';
    menu().dispatchEvent(new Event('change'));
    expect(chosen).toEqual([null]);

    fixture.componentRef.setInput('selectedSessionId', null);
    fixture.detectChanges();
    expect(menu().options).toHaveLength(3);
  });

  it('reports the choice, with null for all sessions', () => {
    for (const value of ['8', '']) {
      menu().value = value;
      menu().dispatchEvent(new Event('change'));
    }
    expect(chosen).toEqual([8, null]);
  });

  describe('while it is open', () => {
    let open: boolean;

    // The tests have no real menu to open
    function openWith(event: Event): void {
      const matches = menu().matches.bind(menu());
      vi.spyOn(menu(), 'matches').mockImplementation((selector) => (selector === ':open' ? open : matches(selector)));
      menu().dispatchEvent(event);
      open = true;
      vi.advanceTimersByTime(500);
    }

    beforeEach(() => {
      open = false;
      vi.useFakeTimers();
    });

    afterEach(() => {
      vi.useRealTimers();
    });

    it.each([
      ['mouse', new Event('pointerdown')],
      ['keyboard', new KeyboardEvent('keydown', { key: ' ' })]
    ])('keeps its entries until it is closed, when opened with the %s', (_, event) => {
      openWith(event);
      receive([{ session_id: 5, username: 'new' }]);
      vi.advanceTimersByTime(500);
      fixture.detectChanges();
      expect(labels()).toEqual(['All sessions', '8 · appuser', '21 · batch']);

      open = false;
      vi.advanceTimersByTime(500);
      fixture.detectChanges();
      expect(labels()).toEqual(['All sessions', '5 · new']);
    });

    it('reports the session that the user saw, and then shows what is really selected', () => {
      fixture.componentRef.setInput('selectedSessionId', 21);
      fixture.detectChanges();
      openWith(new Event('pointerdown'));
      receive([{ session_id: 5, username: 'new' }, { session_id: 21, username: 'batch' }]);

      menu().value = '8';
      menu().dispatchEvent(new Event('change'));
      fixture.detectChanges();
      expect(chosen).toEqual([8]);
      expect(labels()).toEqual(['All sessions', '5 · new', '21 · batch']);
      expect(menu().value).toBe('21');
    });
  });

  it('asks for the sessions before and when it opens, but not for other keys', () => {
    let asked = 0;
    fixture.componentInstance.sessionsNeeded.subscribe(() => { asked += 1; });
    for (const event of [new Event('pointerenter'), new Event('focus'), new Event('pointerdown'), new KeyboardEvent('keydown', { key: 'Enter' })]) {
      menu().dispatchEvent(event);
    }
    expect(asked).toBe(4);

    menu().dispatchEvent(new KeyboardEvent('keydown', { key: 'Tab' }));
    expect(asked).toBe(4);
  });
});
