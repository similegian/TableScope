import { Component, computed, inject, output, signal } from '@angular/core';

import { DatabaseStoreService } from '../../core/database-store.service';
import {
  ThresholdStoreService,
  type ThresholdMetric,
  type ThresholdRule,
  type ThresholdSeverity
} from '../../core/threshold-store.service';
import { ModalDialogDirective } from '../../shared/directives/modal-dialog.directive';
import { FormatSummaryPipe } from '../../shared/pipes/format-summary.pipe';

type RuleKey = Pick<ThresholdRule, 'metric' | 'severity'>;

interface ThresholdDraft extends RuleKey {
  limit: string;
}

const EMPTY_DRAFT: ThresholdDraft = { metric: 'total', severity: 'warning', limit: '' };

function isSameRule(left: RuleKey, right: RuleKey): boolean {
  return left.metric === right.metric && left.severity === right.severity;
}

function parseLimit(limit: string): number | null {
  const normalizedLimit = limit.replaceAll(',', '').trim();
  if (!/^\d+$/u.test(normalizedLimit)) {
    return null;
  }

  const parsedLimit = Number.parseInt(normalizedLimit, 10);
  return parsedLimit > 0 ? parsedLimit : null;
}

function getThresholdRuleLabel(metric: ThresholdMetric, severity: ThresholdSeverity): string {
  return `${severity === 'critical' ? 'Critical' : 'Warning'} · ${getThresholdMetricLabel(metric)}`;
}

function getThresholdMetricLabel(metric: ThresholdMetric): string {
  switch (metric) {
    case 'reads': {
      return 'Reads';
    }
    case 'creates': {
      return 'Creates';
    }
    case 'updates': {
      return 'Updates';
    }
    case 'deletes': {
      return 'Deletes';
    }
    default: {
      return 'Total';
    }
  }
}

@Component({
  selector: 'app-threshold-panel',
  template: `
    <dialog
      appModalDialog
      class="modal-backdrop"
      aria-labelledby="threshold-panel-title"
      (dismiss)="panelClose.emit()"
    >
      <section id="threshold-panel" class="threshold-panel">
        <div class="modal__header">
          <div>
            <h2 id="threshold-panel-title">Threshold rules</h2>
            <p>Rules apply to the active database and update the table live.</p>
          </div>
          <button
            type="button"
            class="button-secondary modal__close"
            aria-label="Close threshold rules"
            (click)="panelClose.emit()"
          >
            X
          </button>
        </div>

        @if (databaseStore.activeDatabase(); as database) {
          <p class="threshold-panel__database">Database: <strong>{{ database.label }}</strong></p>
        }

        <form class="threshold-form" (submit)="saveRule($event)">
          <label>
            <span>Column</span>
            <select data-initial-focus class="monitor-select" [value]="draft().metric" (change)="setMetric($event)">
              <option value="reads">Reads</option>
              <option value="creates">Creates</option>
              <option value="updates">Updates</option>
              <option value="deletes">Deletes</option>
              <option value="total">Total</option>
            </select>
          </label>

          <label>
            <span>Severity</span>
            <select class="monitor-select" [value]="draft().severity" (change)="setSeverity($event)">
              <option value="warning">Warning</option>
              <option value="critical">Critical</option>
            </select>
          </label>

          <label>
            <span>Limit</span>
            <input
              type="number"
              min="1"
              step="1"
              inputmode="numeric"
              [value]="draft().limit"
              (input)="setLimit($event)"
            />
          </label>

          <div class="threshold-form__actions modal__actions">
            <button type="submit" class="button-primary" [disabled]="parsedLimit() === null">
              {{ editingRule() === null ? 'Add rule' : 'Save rule' }}
            </button>
            @if (editingRule() !== null) {
              <button type="button" class="button-secondary" (click)="cancelEdit()">Cancel</button>
            }
          </div>
        </form>

        @if (validationMessage(); as validationMessage) {
          <p class="threshold-panel__validation">{{ validationMessage }}</p>
        }

        @if (thresholdStore.rules().length === 0) {
          <p class="threshold-panel__empty">No threshold rules configured for this database.</p>
        } @else {
          <ul class="threshold-rule-list">
            @for (rule of thresholdStore.rules(); track rule.metric + '-' + rule.severity) {
              <li class="threshold-rule-item">
                <div>
                  <p class="threshold-rule-item__title">{{ thresholdRuleLabel(rule) }}</p>
                  <p class="threshold-rule-item__meta">Triggers when value is at least {{ rule.limit | formatSummary }}</p>
                </div>
                <div class="threshold-rule-item__actions">
                  <button type="button" class="button-secondary" (click)="editRule(rule)">
                    Edit
                  </button>
                  <button
                    type="button"
                    class="button-secondary"
                    (click)="deleteRule(rule)"
                  >
                    Delete
                  </button>
                </div>
              </li>
            }
          </ul>
        }
      </section>
    </dialog>
  `,
  imports: [FormatSummaryPipe, ModalDialogDirective],
  styleUrl: './threshold-panel.component.css'
})
export class ThresholdPanelComponent {
  protected readonly databaseStore = inject(DatabaseStoreService);
  protected readonly thresholdStore = inject(ThresholdStoreService);

  readonly panelClose = output();

  // The rule being changed, or null while a new one is entered
  protected readonly editingRule = signal<RuleKey | null>(null);
  protected readonly draft = signal<ThresholdDraft>(EMPTY_DRAFT);
  protected readonly parsedLimit = computed(() => parseLimit(this.draft().limit));
  protected readonly validationMessage = computed(() =>
    this.draft().limit !== '' && this.parsedLimit() === null ? 'Enter a positive whole number' : null
  );

  protected setMetric(event: Event): void {
    const metric = (event.target as HTMLSelectElement).value as ThresholdMetric;
    this.draft.update((draft) => ({ ...draft, metric }));
  }

  protected setSeverity(event: Event): void {
    const severity = (event.target as HTMLSelectElement).value as ThresholdSeverity;
    this.draft.update((draft) => ({ ...draft, severity }));
  }

  protected setLimit(event: Event): void {
    const limit = (event.target as HTMLInputElement).value;
    this.draft.update((draft) => ({ ...draft, limit }));
  }

  protected saveRule(event: Event): void {
    event.preventDefault();
    const limit = this.parsedLimit();
    if (limit === null) {
      return;
    }

    const { metric, severity } = this.draft();
    const rule: ThresholdRule = { metric, severity, limit };
    const editedRule = this.editingRule();
    if (editedRule === null || isSameRule(editedRule, rule)) {
      this.thresholdStore.upsertRule(rule);
    } else {
      // The rule was moved to another column or severity, so it takes the place of the old one
      const otherRules = this.thresholdStore
        .rules()
        .filter((entry) => !isSameRule(entry, editedRule) && !isSameRule(entry, rule));
      this.thresholdStore.replaceRules([...otherRules, rule]);
    }

    this.editingRule.set(null);
    this.draft.set({ metric, severity, limit: String(limit) });
  }

  protected editRule({ metric, severity, limit }: ThresholdRule): void {
    this.editingRule.set({ metric, severity });
    this.draft.set({ metric, severity, limit: String(limit) });
  }

  protected cancelEdit(): void {
    this.editingRule.set(null);
    this.draft.set(EMPTY_DRAFT);
  }

  protected deleteRule(rule: ThresholdRule): void {
    this.thresholdStore.removeRule(rule.metric, rule.severity);

    const editedRule = this.editingRule();
    if (editedRule !== null && isSameRule(editedRule, rule)) {
      this.cancelEdit();
    }
  }

  protected thresholdRuleLabel(rule: ThresholdRule): string {
    return getThresholdRuleLabel(rule.metric, rule.severity);
  }
}
