import { Component, computed, inject } from '@angular/core';

import { FooterService } from '../core/footer.service';
import { PreferencesStoreService } from '../core/preferences-store.service';
import type { PaginationState } from '../features/monitor/monitor-table.types';

function buildPageButtons(pagination: PaginationState): { label: string; targetPageIndex: number; disabled: boolean }[] {
  return [
    {
      label: '«',
      targetPageIndex: 0,
      disabled: pagination.pageIndex === 0
    },
    {
      label: '‹',
      targetPageIndex: Math.max(0, pagination.pageIndex - 1),
      disabled: pagination.pageIndex === 0
    },
    {
      label: '›',
      targetPageIndex: Math.min(pagination.totalPages - 1, pagination.pageIndex + 1),
      disabled: pagination.pageIndex >= pagination.totalPages - 1
    },
    {
      label: '»',
      targetPageIndex: pagination.totalPages - 1,
      disabled: pagination.pageIndex >= pagination.totalPages - 1
    }
  ];
}

@Component({
  selector: 'app-footer',
  template: `
    @if (footerService.state(); as state) {
      <footer class="app-footer">
        <div class="app-footer__status">
          <span class="app-footer__count">Showing {{ state.pagination.startRow }}–{{ state.pagination.endRow }} of {{ state.pagination.totalRows }} tables</span>
          @if (state.hasActiveThresholdRules) {
            <div class="app-footer__thresholds">
              <span class="app-footer__threshold">
                <span class="app-footer__dot app-footer__dot--warning" aria-hidden="true"></span>
                {{ state.warningCount }} warning{{ state.warningCount === 1 ? '' : 's' }}
              </span>
              <span class="app-footer__threshold">
                <span class="app-footer__dot app-footer__dot--critical" aria-hidden="true"></span>
                {{ state.criticalCount }} critical{{ state.criticalCount === 1 ? '' : 's' }}
              </span>
            </div>
          }
          @if (state.isStale) {
            <span class="app-footer__stale" role="status" aria-live="polite">Stale data</span>
          }
        </div>
        <div class="app-footer__right">
          <label class="app-footer__page-size-label">
            <span>Rows:</span>
            <select class="monitor-select app-footer__page-size" [value]="state.pagination.pageSize" (change)="handlePageSizeChange($event)" aria-label="Rows per page">
              <option value="10">10</option>
              <option value="25">25</option>
              <option value="50">50</option>
              <option value="100">100</option>
            </select>
          </label>
          <div class="pagination" aria-label="Pagination controls">
            @for (button of pageButtons(); track button.label) {
              <button
                type="button"
                class="page-button"
                [disabled]="button.disabled"
                (click)="footerService.goToPage(button.targetPageIndex)"
                [attr.aria-label]="paginationButtonLabel(button.label)"
              >
                {{ button.label }}
              </button>
            }
            <span class="page-indicator">{{ state.pagination.pageIndex + 1 }} / {{ state.pagination.totalPages }}</span>
          </div>
        </div>
      </footer>
    }
  `,
  styleUrl: './app-footer.component.css'
})
export class AppFooterComponent {
  protected readonly footerService = inject(FooterService);
  private readonly preferencesStore = inject(PreferencesStoreService);

  protected readonly pageButtons = computed(() => {
    const state = this.footerService.state();
    return state === null ? [] : buildPageButtons(state.pagination);
  });

  protected paginationButtonLabel(label: string): string {
    switch (label) {
      case '«': {
        return 'First page';
      }
      case '‹': {
        return 'Previous page';
      }
      case '›': {
        return 'Next page';
      }
      default: {
        return 'Last page';
      }
    }
  }

  protected handlePageSizeChange(event: Event): void {
    const target = event.target;
    if (!(target instanceof HTMLSelectElement)) {
      return;
    }

    this.preferencesStore.setPageSize(Number.parseInt(target.value, 10));
    this.footerService.goToPage(0);
  }
}
