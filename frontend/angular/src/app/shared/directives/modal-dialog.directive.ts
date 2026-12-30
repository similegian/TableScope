import { Directive, ElementRef, inject, input, output, type AfterViewInit, type OnDestroy } from '@angular/core';

/**
 * Opens a `<dialog>` as a modal for as long as it is on the page. The browser then keeps the focus inside.
 *
 * - The element marked `data-initial-focus` gets the focus first.
 * - Escape and a click outside the content ask the parent to remove the dialog.
 * - Enter presses the main button, unless the focused element uses Enter itself.
 * - Afterwards the focus returns to where it was. Safari does not focus a button when it is clicked, so a button that
 *   opens a dialog has to focus itself.
 */
@Directive({
  selector: 'dialog[appModalDialog]',
  host: {
    // Clicking text in the dialog then keeps the focus inside, so that Enter still works
    tabindex: '-1',
    '(cancel)': 'handleCancel($event)',
    '(click)': 'handleClick($event)',
    '(keydown.enter)': 'handleEnter($event)'
  }
})
export class ModalDialogDirective implements AfterViewInit, OnDestroy {
  private readonly dialog = inject<ElementRef<HTMLDialogElement>>(ElementRef).nativeElement;
  private readonly opener = this.dialog.ownerDocument.activeElement;

  // Gets the focus afterwards if the element that opened the dialog is gone
  public readonly fallbackFocus = input<HTMLElement | null>(null);
  public readonly dismiss = output();

  public ngAfterViewInit(): void {
    this.dialog.showModal();
    this.dialog.querySelector<HTMLElement>('[data-initial-focus]')?.focus();
  }

  public ngOnDestroy(): void {
    // The browser returns the focus only from a dialog that is still on the page
    const canReturn = this.opener?.isConnected === true && this.opener !== this.dialog.ownerDocument.body;
    const target = canReturn ? this.opener : this.fallbackFocus();
    if (target instanceof HTMLElement) {
      target.focus();
    }
  }

  protected handleCancel(event: Event): void {
    // The parent removes the dialog
    event.preventDefault();
    this.dismiss.emit();
  }

  protected handleClick(event: Event): void {
    if (event.target === this.dialog) {
      this.dismiss.emit();
    }
  }

  protected handleEnter(event: Event): void {
    if (event.target instanceof Element && event.target.matches('a, button, input, textarea')) {
      return;
    }

    event.preventDefault();
    this.dialog.querySelector<HTMLButtonElement>('.modal__actions .button-primary')?.click();
  }
}
