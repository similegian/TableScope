import { Component, computed, input, output } from '@angular/core';
import type { OnChanges, SimpleChanges } from '@angular/core';
import type { AbstractControl, ValidationErrors } from '@angular/forms';
import { FormBuilder, ReactiveFormsModule } from '@angular/forms';

import { UnifiedErrorComponent } from '../../shared/unified-error/unified-error.component';

export interface ServerFormValue {
  name: string;
  baseUrl: string;
  description: string;
}

function validateRequired(control: AbstractControl<string>): ValidationErrors | null {
  const trimmedValue = control.value.trim();
  return trimmedValue.length > 0 ? null : { required: true };
}

function validateUrl(control: AbstractControl<string>): ValidationErrors | null {
  const trimmedValue = control.value.trim();
  if (trimmedValue.length === 0) {
    return { required: true };
  }
  
  try {
    const url = new URL(trimmedValue);
    // Only allow HTTP and HTTPS protocols
    return ['http:', 'https:'].includes(url.protocol) ? null : { url: true };
  } catch {
    return { url: true };
  }
}

function createEmptyFormValue(): ServerFormValue {
  return {
    name: '',
    baseUrl: '',
    description: ''
  };
}

function getDialogTitle(mode: 'add' | 'edit'): string {
  return mode === 'add' ? 'Add server' : 'Edit server';
}

function getSubmitLabel(mode: 'add' | 'edit'): string {
  return mode === 'add' ? 'Save server' : 'Save changes';
}

function getDescriptionText(mode: 'add' | 'edit'): string {
  return mode === 'add'
    ? 'Create a saved server entry before connecting to TableScope.'
    : 'Update the saved server entry details.';
}

@Component({
  selector: 'app-server-form-dialog',
  imports: [ReactiveFormsModule, UnifiedErrorComponent],
  template: `
    <section class="modal">
      <div class="modal__header">
        <div>
          <h2 id="server-form-dialog-title">{{ title() }}</h2>
          <p>{{ descriptionText() }}</p>
        </div>
        <button
          type="button"
          class="button-secondary modal__close"
          [attr.aria-label]="'Close ' + title().toLowerCase()"
          (click)="dismiss.emit()"
        >
          X
        </button>
      </div>

      <form class="form" [formGroup]="formGroup" (ngSubmit)="submitForm()">
        <label class="field">
          <span>Name</span>
          <input data-initial-focus type="text" formControlName="name" />
        </label>

        <label class="field">
          <span>Base URL</span>
          <input type="url" formControlName="baseUrl" placeholder="http://localhost:3001" />
        </label>

        <label class="field">
          <span>Description</span>
          <textarea rows="3" formControlName="description"></textarea>
        </label>

        @if (errorMessage(); as message) {
          <app-unified-error [message]="message" [dismissible]="false" />
        }

        <div class="modal__actions">
          <button type="submit" class="button-primary" [disabled]="formGroup.invalid">{{ submitLabel() }}</button>
          <button type="button" class="button-secondary" (click)="dismiss.emit()">Cancel</button>
        </div>
      </form>
    </section>
  `,
  styles: `
    /* Lets the shared modal size itself against the backdrop */
    :host {
      display: contents;
    }
  `
})
export class ServerFormDialogComponent implements OnChanges {
  private readonly formBuilder = new FormBuilder();

  public readonly mode = input<'add' | 'edit'>('add');
  public readonly value = input<ServerFormValue | null>(null);
  public readonly errorMessage = input<string | null>(null);
  public readonly save = output<ServerFormValue>();
  public readonly dismiss = output();

  public readonly formGroup = this.formBuilder.nonNullable.group({
    name: this.formBuilder.nonNullable.control('', { validators: [validateRequired] }),
    baseUrl: this.formBuilder.nonNullable.control('', { validators: [validateUrl] }),
    description: ['']
  });

  protected readonly title = computed(() => getDialogTitle(this.mode()));
  protected readonly submitLabel = computed(() => getSubmitLabel(this.mode()));
  protected readonly descriptionText = computed(() => getDescriptionText(this.mode()));

  public constructor() {
    this.formGroup.reset(createEmptyFormValue());
  }

  public ngOnChanges(changes: SimpleChanges): void {
    // Other inputs, such as an error message, must not wipe what the user typed
    if (changes['value']) {
      this.formGroup.reset(this.value() ?? createEmptyFormValue());
    }
  }

  public submitForm(): void {
    if (this.formGroup.invalid) {
      this.formGroup.markAllAsTouched();
      return;
    }

    const formValue = this.formGroup.getRawValue();
    this.save.emit({
      name: formValue.name.trim(),
      baseUrl: formValue.baseUrl.trim(),
      description: formValue.description.trim()
    });
  }
}
