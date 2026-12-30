import { TestBed } from '@angular/core/testing';

import { DatabaseStoreService } from './database-store.service';
import { ServerStoreService } from './server-store.service';
import type { TableDeltaRow } from './stats.service';
import { ThresholdStoreService, type ThresholdRule } from './threshold-store.service';

const readsWarning: ThresholdRule = { metric: 'reads', severity: 'warning', limit: 10 };
const readsCritical: ThresholdRule = { metric: 'reads', severity: 'critical', limit: 50 };
const totalWarning: ThresholdRule = { metric: 'total', severity: 'warning', limit: 100 };

function row(reads: number, total = reads): TableDeltaRow {
  return { table_name: 'customer', reads, creates: 0, updates: 0, deletes: 0, total };
}

describe('ThresholdStoreService', () => {
  beforeEach(() => {
    globalThis.localStorage.clear();
    globalThis.localStorage.setItem(
      'tablescope.servers',
      JSON.stringify([{ id: 'server-1', name: 'Local', baseUrl: 'http://localhost:3001', description: '' }])
    );
    TestBed.inject(ServerStoreService).selectServer('server-1');
    const databaseStore = TestBed.inject(DatabaseStoreService);
    databaseStore.setDatabases([{ db_id: 'sports', label: 'Sports' }, { db_id: 'inventory', label: 'Inventory' }]);
    databaseStore.selectDatabase('sports');
  });

  describe('matching', () => {
    it.each([
      [9, null],
      [10, 'warning'],
      [49, 'warning'],
      [50, 'critical']
    ])('gives %i reads the severity %s', (reads, severity) => {
      const store = TestBed.inject(ThresholdStoreService);
      store.replaceRules([readsWarning, readsCritical]);

      expect(store.getCellMatch(row(reads), 'reads')).toEqual(severity === null ? null : { metric: 'reads', severity });
      expect(store.getRowSeverity(row(reads))).toBe(severity);
    });

    it('marks only the cell a rule is about, and the row with the highest severity of any cell', () => {
      const store = TestBed.inject(ThresholdStoreService);
      store.replaceRules([readsCritical, totalWarning]);

      expect(store.getCellMatch(row(50, 100), 'total')).toEqual({ metric: 'total', severity: 'warning' });
      expect(store.getCellMatch(row(50, 100), 'creates')).toBeNull();
      expect(store.getRowSeverity(row(50, 100))).toBe('critical');
    });

    it('marks nothing without rules', () => {
      expect(TestBed.inject(ThresholdStoreService).getRowSeverity(row(1000))).toBeNull();
    });
  });

  describe('rules', () => {
    it('adds, replaces, sorts and removes rules, and saves them', () => {
      const store = TestBed.inject(ThresholdStoreService);
      store.upsertRule(totalWarning);
      store.upsertRule(readsWarning);
      store.upsertRule(readsCritical);
      expect(store.rules()).toEqual([readsCritical, readsWarning, totalWarning]);

      store.upsertRule({ ...readsWarning, limit: 20 });
      expect(store.rules()).toEqual([readsCritical, { ...readsWarning, limit: 20 }, totalWarning]);

      store.removeRule('reads', 'warning');
      expect(store.rules()).toEqual([readsCritical, totalWarning]);
      expect(JSON.parse(globalThis.localStorage.getItem('tablescope.thresholds') ?? '')).toEqual({
        'server-1::sports': [readsCritical, totalWarning]
      });
    });

    it('belong to one database', () => {
      const store = TestBed.inject(ThresholdStoreService);
      store.upsertRule(readsWarning);

      TestBed.inject(DatabaseStoreService).selectDatabase('inventory');
      expect(store.rules()).toEqual([]);
      TestBed.inject(DatabaseStoreService).selectDatabase('sports');
      expect(store.rules()).toEqual([readsWarning]);
    });

    it('are restored without the damaged ones', () => {
      const damaged = [
        null, 'text', { ...readsWarning, metric: 'x' }, { ...readsWarning, severity: 'x' },
        { ...readsWarning, limit: 0 }, { ...readsWarning, limit: 1.5 }, { ...readsWarning, limit: '10' }
      ];
      globalThis.localStorage.setItem('tablescope.thresholds', JSON.stringify({ 'server-1::sports': [...damaged, readsWarning] }));

      expect(TestBed.inject(ThresholdStoreService).rules()).toEqual([readsWarning]);
    });
  });
});
