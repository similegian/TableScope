import { TestBed, type ComponentFixture } from '@angular/core/testing';

import { DatabaseStoreService } from '../../core/database-store.service';
import { ServerStoreService } from '../../core/server-store.service';
import { ThresholdStoreService } from '../../core/threshold-store.service';
import { ThresholdPanelComponent } from './threshold-panel.component';

describe('ThresholdPanelComponent', () => {
  let fixture: ComponentFixture<ThresholdPanelComponent>;
  let panel: HTMLElement;
  let store: ThresholdStoreService;

  function button(name: string): HTMLButtonElement {
    const match = [...panel.querySelectorAll('button')].find((candidate) => candidate.textContent.trim() === name);
    if (match === undefined) {
      throw new TypeError(`There is no "${name}" button.`);
    }
    return match;
  }

  function fields(): { column: HTMLSelectElement; severity: HTMLSelectElement; limit: HTMLInputElement } {
    const [column, severity] = panel.querySelectorAll('select');
    const limit = panel.querySelector('input');
    if (column === undefined || severity === undefined || limit === null) {
      throw new TypeError('Expected the rule form.');
    }
    return { column, severity, limit };
  }

  function formValues(): string[] {
    const { column, severity, limit } = fields();
    return [column.value, severity.value, limit.value];
  }

  function texts(selector: string): string[] {
    return Array.from(panel.querySelectorAll(selector), (element) => element.textContent.trim());
  }

  async function click(element: HTMLElement): Promise<void> {
    element.click();
    await fixture.whenStable();
  }

  async function enter(field: HTMLInputElement | HTMLSelectElement, value: string): Promise<void> {
    field.value = value;
    field.dispatchEvent(new Event(field instanceof HTMLSelectElement ? 'change' : 'input'));
    await fixture.whenStable();
  }

  beforeEach(async () => {
    globalThis.localStorage.clear();
    const serverStore = TestBed.inject(ServerStoreService);
    serverStore.addServer({ name: 'Local', baseUrl: 'http://localhost:3001', description: '' });
    serverStore.selectServer(serverStore.servers()[0]?.id ?? '');
    const databaseStore = TestBed.inject(DatabaseStoreService);
    databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports 2020' }]);
    databaseStore.selectDatabase('sports');
    store = TestBed.inject(ThresholdStoreService);

    fixture = TestBed.createComponent(ThresholdPanelComponent);
    panel = fixture.nativeElement as HTMLElement;
    await fixture.whenStable();
  });

  it('opens as a named dialog for the active database, ready for a new rule', () => {
    expect(panel.querySelector('dialog')?.getAttribute('aria-labelledby')).toBe('threshold-panel-title');
    expect(texts('.threshold-panel__database')).toEqual(['Database: Sports 2020']);
    expect(texts('.threshold-panel__empty')).toEqual(['No threshold rules configured for this database.']);
    expect(document.activeElement).toBe(fields().column);
    expect(formValues()).toEqual(['total', 'warning', '']);
    expect(button('Add rule').disabled).toBe(true);
  });

  it('lists each rule with its column, severity and shortened limit', async () => {
    store.replaceRules([
      { metric: 'reads', severity: 'warning', limit: 500 },
      { metric: 'creates', severity: 'critical', limit: 15_000 },
      { metric: 'updates', severity: 'warning', limit: 2_500_000 },
      { metric: 'deletes', severity: 'critical', limit: 1000 },
      { metric: 'total', severity: 'warning', limit: 1 }
    ]);
    await fixture.whenStable();

    expect(texts('.threshold-rule-item > div:first-child')).toEqual([
      'Critical · CreatesTriggers when value is at least 15.0K',
      'Critical · DeletesTriggers when value is at least 1,000',
      'Warning · ReadsTriggers when value is at least 500',
      'Warning · TotalTriggers when value is at least 1',
      'Warning · UpdatesTriggers when value is at least 2.5M'
    ]);
  });

  it('accepts only a positive whole number', async () => {
    for (const limit of ['-5', '0', '1.5']) {
      await enter(fields().limit, limit);
      expect(button('Add rule').disabled, limit).toBe(true);
      expect(texts('.threshold-panel__validation'), limit).toEqual(['Enter a positive whole number']);
    }

    await enter(fields().limit, '5');
    expect(button('Add rule').disabled).toBe(false);
    expect(texts('.threshold-panel__validation')).toEqual([]);
  });

  it('adds a rule and keeps the form filled for the next one', async () => {
    await enter(fields().column, 'creates');
    await enter(fields().severity, 'critical');
    await enter(fields().limit, '20');
    await click(button('Add rule'));

    expect(store.rules()).toEqual([{ metric: 'creates', severity: 'critical', limit: 20 }]);
    expect(formValues()).toEqual(['creates', 'critical', '20']);
  });

  it('replaces the edited rule when its column changes, and the rule already there', async () => {
    store.replaceRules([
      { metric: 'reads', severity: 'warning', limit: 1 },
      { metric: 'total', severity: 'warning', limit: 2 }
    ]);
    await fixture.whenStable();
    await click(button('Edit'));
    expect(formValues()).toEqual(['reads', 'warning', '1']);

    await enter(fields().column, 'total');
    await click(button('Save rule'));

    expect(store.rules()).toEqual([{ metric: 'total', severity: 'warning', limit: 1 }]);
    expect(button('Add rule')).toBeDefined();
  });

  it('forgets the changes when editing is cancelled', async () => {
    store.upsertRule({ metric: 'reads', severity: 'warning', limit: 1 });
    await fixture.whenStable();
    await click(button('Edit'));
    await enter(fields().limit, '99');
    await click(button('Cancel'));

    expect(store.rules()).toEqual([{ metric: 'reads', severity: 'warning', limit: 1 }]);
    expect(formValues()).toEqual(['total', 'warning', '']);
  });

  it('stops editing when the edited rule is deleted', async () => {
    store.upsertRule({ metric: 'reads', severity: 'warning', limit: 1 });
    await fixture.whenStable();
    await click(button('Edit'));
    await click(button('Delete'));

    expect(store.rules()).toEqual([]);
    expect(formValues()).toEqual(['total', 'warning', '']);
    expect(button('Add rule').disabled).toBe(true);
  });

  it('asks to be closed by the close button and by a click outside', async () => {
    const close = vi.fn();
    fixture.componentInstance.panelClose.subscribe(close);

    await click(button('X'));
    expect(close).toHaveBeenCalledTimes(1);

    const dialog = panel.querySelector('dialog');
    dialog?.click();
    expect(close).toHaveBeenCalledTimes(2);
  });
});
