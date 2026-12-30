import { TestBed } from '@angular/core/testing';
import { ChangeDetectionStrategy, Component } from '@angular/core';

import { ServerFormDialogComponent } from './server-form-dialog.component';
import type { ServerFormValue } from './server-form-dialog.component';

type TestDialogComponent = ServerFormDialogComponent & {
  submitForm(): void;
};

@Component({
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [ServerFormDialogComponent],
  template: `
    <app-server-form-dialog
      [mode]="mode"
      [value]="value"
      (save)="handleSave($event)"
      (dismiss)="handleDismiss()"
    />
  `
})
class HostServerFormDialogComponent {
  public mode: 'add' | 'edit' = 'add';
  public value: ServerFormValue | null = null;
  public savedValue: ServerFormValue | null = null;
  public dismissed = false;

  public handleSave(value: ServerFormValue): void {
    this.savedValue = value;
  }

  public handleDismiss(): void {
    this.dismissed = true;
  }
}

describe('ServerFormDialogComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [HostServerFormDialogComponent]
    }).compileComponents();
  });

  it('renders add mode by default', () => {
    const fixture = TestBed.createComponent(HostServerFormDialogComponent);
    fixture.detectChanges();

    const element = fixture.nativeElement as HTMLElement;

    expect(element.textContent).toContain('Add server');
    expect(element.textContent).toContain('Create a saved server entry before connecting to TableScope.');
    expect(element.textContent).toContain('Save server');
  });

  it('resets the form from the provided edit value and emits trimmed values on save', () => {
    const fixture = TestBed.createComponent(HostServerFormDialogComponent);
    const hostComponent = fixture.componentInstance;

    hostComponent.mode = 'edit';
    hostComponent.value = {
      name: ' Local API ',
      baseUrl: ' http://localhost:3100 ',
      description: ' Updated endpoint '
    };
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const nameInput = nativeElement.querySelector('input[formControlName="name"]');
    if (!(nameInput instanceof HTMLInputElement)) {
      throw new TypeError('Expected the name input to be present.');
    }
    expect(nameInput.value).toBe(' Local API ');

    const dialogComponent = readDialogComponent(fixture);
    dialogComponent.submitForm();

    expect(hostComponent.savedValue).toEqual({
      name: 'Local API',
      baseUrl: 'http://localhost:3100',
      description: 'Updated endpoint'
    });
  });

  it('emits cancel when the cancel button is pressed', () => {
    const fixture = TestBed.createComponent(HostServerFormDialogComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const cancelButton = nativeElement.querySelector('button.button-secondary');
    if (!(cancelButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected the cancel button to be present.');
    }
    cancelButton.click();

    expect(hostComponent.dismissed).toBe(true);
  });

  it('allows server names with spaces', () => {
    const fixture = TestBed.createComponent(HostServerFormDialogComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const nameInput = nativeElement.querySelector('input[formControlName="name"]');
    if (!(nameInput instanceof HTMLInputElement)) {
      throw new TypeError('Expected the name input to be present.');
    }

    // Simulate user typing a server name with spaces
    nameInput.value = '';
    nameInput.dispatchEvent(new Event('input'));
    fixture.detectChanges();

    const nameControl = readDialogComponent(fixture).formGroup.controls.name;
    expect(nameControl.hasError('required')).toBe(true);

    const serverName = 'My Production Server';
    nameInput.value = serverName;
    nameInput.dispatchEvent(new Event('input'));
    fixture.detectChanges();
    expect(nameControl.valid).toBe(true);

    // Fill in other required fields
    const baseUrlInput = nativeElement.querySelector('input[formControlName="baseUrl"]');
    if (!(baseUrlInput instanceof HTMLInputElement)) {
      throw new TypeError('Expected the baseUrl input to be present.');
    }
    baseUrlInput.value = 'http://localhost:3001';
    baseUrlInput.dispatchEvent(new Event('input'));
    fixture.detectChanges();

    // Verify entire form is valid before submission
    const dialogComponent = readDialogComponent(fixture);
    expect(dialogComponent.formGroup.valid).toBe(true);

    // Submit the form
    dialogComponent.submitForm();

    expect(hostComponent.savedValue).toEqual({
      name: serverName,
      baseUrl: 'http://localhost:3001',
      description: ''
    });
  });
});

function readDialogComponent(fixture: {
  debugElement: { children: Array<{ componentInstance: unknown }> };
}): TestDialogComponent {
  const componentInstance = fixture.debugElement.children[0]?.componentInstance;
  if (!(componentInstance instanceof ServerFormDialogComponent)) {
    throw new TypeError('Expected the server form dialog component to be rendered.');
  }

  return componentInstance;
}
