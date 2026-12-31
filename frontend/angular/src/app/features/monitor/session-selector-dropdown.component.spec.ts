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
});
