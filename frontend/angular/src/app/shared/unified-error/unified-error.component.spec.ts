import { Component, signal } from '@angular/core';
import { TestBed, type ComponentFixture } from '@angular/core/testing';

import { UnifiedErrorComponent } from './unified-error.component';

@Component({
  imports: [UnifiedErrorComponent],
  template: `
    <app-unified-error
      [message]="message()"
      [severity]="severity()"
      [dismissible]="dismissible()"
      [autoClear]="autoClear()"
      (dismissed)="dismiss()"
    >
      <button type="button" class="action">Try again</button>
    </app-unified-error>
  `
})
class HostComponent {
  public readonly message = signal<string | null>(null);
  public readonly severity = signal<'error' | 'warning'>('error');
  public readonly dismissible = signal(true);
  public readonly autoClear = signal(false);
  public readonly dismiss = vi.fn();
}

describe('UnifiedErrorComponent', () => {
  let fixture: ComponentFixture<HostComponent>;
  let host: HostComponent;

  function text(selector: string): string | undefined {
    return (fixture.nativeElement as HTMLElement).querySelector(selector)?.textContent.trim();
  }

  function alert(): Element | null {
    return (fixture.nativeElement as HTMLElement).querySelector('[role="alert"]');
  }

  beforeEach(() => {
    fixture = TestBed.createComponent(HostComponent);
    host = fixture.componentInstance;
    fixture.detectChanges();
  });

  it('shows nothing without a message', () => {
    expect(alert()).toBeNull();
  });

  it('shows a message with the content placed inside', () => {
    host.message.set('Could not connect');
    fixture.detectChanges();

    expect(text('.error__message > span')).toBe('Could not connect');
    expect(text('.error__message .action')).toBe('Try again');
    expect(alert()?.classList).not.toContain('error--warning');

    host.severity.set('warning');
    fixture.detectChanges();
    expect(alert()?.classList).toContain('error--warning');
  });

  it('asks its owner to remove the message', () => {
    host.message.set('Could not connect');
    fixture.detectChanges();
    const button = (fixture.nativeElement as HTMLElement).querySelector<HTMLButtonElement>('[aria-label="Dismiss error message"]');
    button?.click();
    expect(host.dismiss).toHaveBeenCalledOnce();

    host.dismissible.set(false);
    fixture.detectChanges();
    expect(text('[aria-label="Dismiss error message"]')).toBeUndefined();
  });

  describe('auto-clear', () => {
    beforeEach(() => {
      vi.useFakeTimers();
    });

    afterEach(() => {
      vi.useRealTimers();
    });

    it('asks to remove the message after five seconds, counted from the latest one', () => {
      host.autoClear.set(true);
      host.message.set('First');
      fixture.detectChanges();
      vi.advanceTimersByTime(4000);
      host.message.set('Second');
      fixture.detectChanges();

      vi.advanceTimersByTime(4999);
      expect(host.dismiss).not.toHaveBeenCalled();
      vi.advanceTimersByTime(1);
      expect(host.dismiss).toHaveBeenCalledOnce();
    });

    it('does nothing when it is off, or once the message is gone', () => {
      host.message.set('Stays');
      fixture.detectChanges();
      vi.advanceTimersByTime(10_000);

      host.autoClear.set(true);
      fixture.detectChanges();
      fixture.destroy();
      vi.advanceTimersByTime(10_000);
      expect(host.dismiss).not.toHaveBeenCalled();
    });
  });
});
