import { Component, effect, input, output } from '@angular/core';

const AUTO_CLEAR_MILLISECONDS = 5000;

/**
 * Shows a message. It keeps nothing itself: whoever owns the message removes it when `dismissed` is emitted.
 */
@Component({
  selector: 'app-unified-error',
  templateUrl: './unified-error.component.html',
  styleUrl: './unified-error.component.css'
})
export class UnifiedErrorComponent {
  readonly message = input<string | null>(null);
  readonly severity = input<'error' | 'warning'>('error');
  readonly dismissible = input<boolean>(true);
  readonly autoClear = input<boolean>(false);
  readonly dismissed = output();

  public constructor() {
    effect((onCleanup) => {
      if (!this.autoClear() || this.message() === null) {
        return;
      }

      const timeout = setTimeout(() => {
        this.dismissed.emit();
      }, AUTO_CLEAR_MILLISECONDS);
      onCleanup(() => {
        clearTimeout(timeout);
      });
    });
  }
}
