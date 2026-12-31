import { Component, computed, input, output } from '@angular/core';
import type { SessionEntry } from '../../core/session-store.service';
import { formatSessionLabel } from './controls-bar.utility';

@Component({
  selector: 'app-session-selector-dropdown',
  template: `
    <label class="monitor-page__field monitor-page__field--select">
      <span class="sr-only">Session selector</span>
      <select
        class="monitor-select"
        (change)="handleSessionChange($event)"
        aria-label="Session selector"
      >
        <option value="" [selected]="selectedSessionId() === null">All sessions</option>
        @for (session of sessions(); track session.session_id) {
          <option [value]="session.session_id" [selected]="session.session_id === selectedSessionId()">
            {{ formatSessionLabel(session) }}
          </option>
        }
        @if (uncheckedSessionId(); as sessionId) {
          <option [value]="sessionId" selected>{{ sessionId }} · not checked</option>
        }
      </select>
    </label>
  `,
  styleUrl: './session-selector-dropdown.component.css'
})
export class SessionSelectorDropdownComponent {
  readonly selectedSessionId = input<number | null>(null);
  readonly sessions = input<readonly SessionEntry[]>([]);
  readonly sessionSelect = output<number | null>();

  // After a failed start. Without it, the menu would show all sessions as chosen, and nobody could choose them
  protected readonly uncheckedSessionId = computed(() => {
    const selected = this.selectedSessionId();
    return this.sessions().some((session) => session.session_id === selected) ? null : selected;
  });

  protected handleSessionChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLSelectElement)) {
      return;
    }

    const selectedValue = target.value;
    const parsedSessionId = selectedValue.length === 0 ? null : Number.parseInt(selectedValue, 10);
    this.sessionSelect.emit(Number.isNaN(parsedSessionId ?? Number.NaN) ? null : parsedSessionId);
  }

  protected formatSessionLabel = formatSessionLabel;
}
