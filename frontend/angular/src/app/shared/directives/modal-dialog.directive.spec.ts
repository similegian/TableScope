import { Component, signal } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { ModalDialogDirective } from './modal-dialog.directive';

@Component({
  imports: [ModalDialogDirective],
  template: `
    @if (hasOpener()) {
      <button id="opener" type="button" (click)="open.set(true)">Open</button>
    }
    <button #fallback id="fallback" type="button">Fallback</button>
    @if (open()) {
      <dialog appModalDialog [fallbackFocus]="fallback" (dismiss)="open.set(false)">
        <p>Text</p>
        <button id="close" type="button">X</button>
        <select data-initial-focus aria-label="Choice"><option>One</option></select>
        <div class="modal__actions">
          <button class="button-primary" type="button" (click)="save()">Save</button>
        </div>
      </dialog>
    }
  `
})
class HostComponent {
  public readonly open = signal(false);
  public readonly hasOpener = signal(true);
  public readonly save = vi.fn();
}

async function openDialog(): Promise<{ host: HostComponent; find: (selector: string) => HTMLElement; settle: () => Promise<unknown> }> {
  const fixture = TestBed.createComponent(HostComponent);
  const find = (selector: string): HTMLElement => {
    const element = (fixture.nativeElement as HTMLElement).querySelector<HTMLElement>(selector);
    if (element === null) {
      throw new TypeError(`Expected ${selector} on the page.`);
    }
    return element;
  };
  await fixture.whenStable();
  find('#opener').focus();
  find('#opener').click();
  await fixture.whenStable();
  return { host: fixture.componentInstance, find, settle: () => fixture.whenStable() };
}

function pressEnter(target: HTMLElement): void {
  target.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true, cancelable: true }));
}

describe('ModalDialogDirective', () => {
  it('opens as a modal with the focus on the marked element', async () => {
    const showModal = vi.spyOn(HTMLDialogElement.prototype, 'showModal');
    const { find } = await openDialog();

    expect(showModal).toHaveBeenCalledOnce();
    expect(document.activeElement).toBe(find('select'));
  });

  it('closes on escape and returns the focus to the opener', async () => {
    const { host, find, settle } = await openDialog();

    // What browsers send when escape is pressed
    const event = new Event('cancel', { cancelable: true });
    find('dialog').dispatchEvent(event);
    await settle();

    expect(event.defaultPrevented).toBe(true);
    expect(host.open()).toBe(false);
    expect(document.activeElement).toBe(find('#opener'));
  });

  it('moves the focus to the fallback when the opener is gone', async () => {
    const { host, find, settle } = await openDialog();

    host.hasOpener.set(false);
    host.open.set(false);
    await settle();

    expect(document.activeElement).toBe(find('#fallback'));
  });

  it('moves the focus to the fallback when nothing had the focus before', async () => {
    const fixture = TestBed.createComponent(HostComponent);
    await fixture.whenStable();
    expect(document.activeElement).toBe(document.body);

    fixture.componentInstance.open.set(true);
    await fixture.whenStable();
    fixture.componentInstance.open.set(false);
    await fixture.whenStable();

    expect(document.activeElement).toBe((fixture.nativeElement as HTMLElement).querySelector('#fallback'));
  });

  it('closes on a click outside the content only', async () => {
    const { host, find } = await openDialog();

    find('p').click();
    expect(host.open()).toBe(true);

    find('dialog').click();
    expect(host.open()).toBe(false);
  });

  it('presses the main button on enter, unless a button has the focus', async () => {
    const { host, find } = await openDialog();

    pressEnter(find('#close'));
    expect(host.save).not.toHaveBeenCalled();

    pressEnter(find('select'));
    pressEnter(find('dialog'));
    expect(host.save).toHaveBeenCalledTimes(2);
  });
});
