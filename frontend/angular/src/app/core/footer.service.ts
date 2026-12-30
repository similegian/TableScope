import { Injectable, computed, signal, type Signal } from '@angular/core';

import type { PaginationState } from '../features/monitor/monitor-table.types';

export interface FooterState {
  pagination: PaginationState;
  hasActiveThresholdRules: boolean;
  warningCount: number;
  criticalCount: number;
  isStale: boolean;
}

/**
 * Connects the footer with the page above it. The page provides what the footer shows,
 * and the footer changes the page index.
 */
@Injectable({
  providedIn: 'root'
})
export class FooterService {
  private readonly sourceState = signal<Signal<FooterState> | null>(null);
  private readonly pageIndexState = signal(0);

  // Null while no page uses the footer, which hides it
  public readonly state = computed(() => this.sourceState()?.() ?? null);
  public readonly pageIndex = this.pageIndexState.asReadonly();

  public show(source: Signal<FooterState>): void {
    this.pageIndexState.set(0);
    this.sourceState.set(source);
  }

  public hide(): void {
    this.sourceState.set(null);
  }

  public goToPage(pageIndex: number): void {
    this.pageIndexState.set(pageIndex);
  }
}
