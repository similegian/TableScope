import { Component, DestroyRef, afterRenderEffect, computed, inject, input, output, signal, viewChild } from '@angular/core';
import type { ElementRef } from '@angular/core';
import type { SessionEntry } from '../../core/session-store.service';
import { formatSessionLabel } from './controls-bar.utility';

interface SessionMenu {
  sessions: readonly SessionEntry[];
  selectedId: number | null;
}

const OPEN_CHECK_INTERVAL_MS = 100;

function isOpen(menu: HTMLSelectElement): boolean {
  try {
    return menu.matches(':open');
  } catch {
    // Older browsers do not know it
    return false;
  }
}

@Component({
  selector: 'app-session-selector-dropdown',
  template: `
    <label class="monitor-page__field monitor-page__field--select">
      <span class="sr-only">Session selector</span>
      <!-- There is no event for opening. Loading already when the pointer or the focus arrives gives the answer time to come -->
      <select
        #menu
        class="monitor-select"
        (pointerenter)="sessionsNeeded.emit()"
        (focus)="sessionsNeeded.emit()"
        (pointerdown)="handleOpening()"
        (keydown)="handleKeydown($event)"
        (change)="handleSessionChange($event)"
        aria-label="Session selector"
      >
        <option value="" [selected]="shown().selectedId === null">All sessions</option>
        @for (session of shown().sessions; track session.session_id) {
          <option [value]="session.session_id" [selected]="session.session_id === shown().selectedId">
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
  // The user is about to look at the list
  readonly sessionsNeeded = output();

  private readonly menu = viewChild.required<ElementRef<HTMLSelectElement>>('menu');
  private readonly latest = computed<SessionMenu>(() => ({ sessions: this.sessions(), selectedId: this.selectedSessionId() }));
  // What an open menu shows. Some browsers would not show changes, and could take the choice for another session
  private readonly held = signal<SessionMenu | null>(null);
  private openCheck: ReturnType<typeof setInterval> | undefined;
  protected readonly shown = computed(() => this.held() ?? this.latest());

  // After a failed start. Without it, the menu would show all sessions as chosen, and nobody could choose them
  protected readonly uncheckedSessionId = computed(() => {
    const { sessions, selectedId: selected } = this.shown();
    return sessions.some((session) => session.session_id === selected) ? null : selected;
  });

  public constructor() {
    // The user may have chosen a session that has ended meanwhile. Nothing changes then, so the menu would keep showing it
    afterRenderEffect(() => {
      this.menu().nativeElement.value = String(this.shown().selectedId ?? '');
    });
    inject(DestroyRef).onDestroy(() => { this.release(); });
  }

  protected handleOpening(): void {
    this.sessionsNeeded.emit();
    this.held.set(this.shown());
    clearInterval(this.openCheck);
    this.openCheck = setInterval(() => {
      if (!isOpen(this.menu().nativeElement)) {
        this.release();
      }
    }, OPEN_CHECK_INTERVAL_MS);
  }

  protected handleKeydown({ key }: KeyboardEvent): void {
    if ([' ', 'Enter', 'ArrowDown', 'ArrowUp', 'F4'].includes(key) && !isOpen(this.menu().nativeElement)) {
      this.handleOpening();
    }
  }

  protected handleSessionChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLSelectElement)) {
      return;
    }

    const selectedValue = target.value;
    const parsedSessionId = selectedValue.length === 0 ? null : Number.parseInt(selectedValue, 10);
    this.sessionSelect.emit(Number.isNaN(parsedSessionId ?? Number.NaN) ? null : parsedSessionId);
    this.release();
  }

  private release(): void {
    clearInterval(this.openCheck);
    this.held.set(null);
  }

  protected formatSessionLabel = formatSessionLabel;
}
