import { Injectable } from '@angular/core';

import { databaseScopedSignal } from './database-scoped-signal.utility';
import type { TableDeltaRow } from './stats.service';

const METRICS = ['reads', 'creates', 'updates', 'deletes', 'total'] as const;
const SEVERITIES = ['warning', 'critical'] as const;

export type ThresholdMetric = (typeof METRICS)[number];
export type ThresholdSeverity = (typeof SEVERITIES)[number];

export interface ThresholdRule {
  metric: ThresholdMetric;
  severity: ThresholdSeverity;
  limit: number;
}

export interface ThresholdMatch {
  metric: ThresholdMetric;
  severity: ThresholdSeverity;
}

function isThresholdRule(value: unknown): value is ThresholdRule {
  if (typeof value !== 'object' || value === null) {
    return false;
  }

  const { metric, severity, limit } = value as Partial<ThresholdRule>;
  return METRICS.some((entry) => entry === metric)
    && SEVERITIES.some((entry) => entry === severity)
    && typeof limit === 'number'
    && Number.isInteger(limit)
    && limit > 0;
}

function parseRules(stored: unknown): readonly ThresholdRule[] {
  return Array.isArray(stored) ? stored.filter((entry) => isThresholdRule(entry)) : [];
}

@Injectable({
  providedIn: 'root'
})
export class ThresholdStoreService {
  private readonly rulesState = databaseScopedSignal('tablescope.thresholds', parseRules, []);

  // The rules of the active database
  public readonly rules = this.rulesState.value;

  public getCellMatch(row: TableDeltaRow, metric: ThresholdMetric): ThresholdMatch | null {
    const severity = this.highestSeverity(row, this.rules().filter((rule) => rule.metric === metric));
    return severity === null ? null : { metric, severity };
  }

  public getRowSeverity(row: TableDeltaRow): ThresholdSeverity | null {
    return this.highestSeverity(row, this.rules());
  }

  // Replaces the rule with the same metric and severity, if there is one
  public upsertRule(rule: ThresholdRule): void {
    this.replaceRules([...this.rulesExcept(rule.metric, rule.severity), rule]);
  }

  public removeRule(metric: ThresholdMetric, severity: ThresholdSeverity): void {
    this.replaceRules(this.rulesExcept(metric, severity));
  }

  public replaceRules(rules: readonly ThresholdRule[]): void {
    this.rulesState.set(
      rules.toSorted((left, right) => left.metric.localeCompare(right.metric) || left.severity.localeCompare(right.severity))
    );
  }

  private rulesExcept(metric: ThresholdMetric, severity: ThresholdSeverity): ThresholdRule[] {
    return this.rules().filter((rule) => rule.metric !== metric || rule.severity !== severity);
  }

  private highestSeverity(row: TableDeltaRow, rules: readonly ThresholdRule[]): ThresholdSeverity | null {
    const reached = rules.filter((rule) => row[rule.metric] >= rule.limit);
    if (reached.some((rule) => rule.severity === 'critical')) {
      return 'critical';
    }

    return reached.length > 0 ? 'warning' : null;
  }
}
