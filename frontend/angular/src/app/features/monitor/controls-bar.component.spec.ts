import { ChangeDetectionStrategy, Component } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import type { AutoRefreshIntervalSeconds } from '../../core/preferences-store.service';
import type { SessionEntry } from '../../core/session-store.service';
import type { ComparisonWindow } from '../../core/stats.service';
import { ControlsBarComponent } from './controls-bar.component';

@Component({
  changeDetection: ChangeDetectionStrategy.Eager,
  imports: [ControlsBarComponent],
  template: `
    <app-controls-bar
      [searchTerm]="searchTerm"
      [selectedSessionId]="selectedSessionId"
      [sessions]="sessions"
      [comparisonWindow]="comparisonWindow"
      [hideInactive]="hideInactive"
      [autoRefreshIntervalSeconds]="autoRefreshIntervalSeconds"
      [thresholdPanelOpen]="thresholdPanelOpen"
      [loading]="loading"
      (searchTermChange)="handleSearchTermChange($event)"
      (sessionSelect)="handleSessionSelect($event)"
      (comparisonWindowChange)="handleComparisonWindowChange($event)"
      (hideInactiveChange)="handleHideInactiveChange($event)"
      (autoRefreshIntervalChange)="handleAutoRefreshIntervalChange($event)"
      (thresholdToggle)="handleThresholdToggle()"
      (refreshData)="handleRefreshData()"
      (resetBaseline)="handleResetBaseline()"
      (exportCsv)="handleExportCsv()"
    />
  `
})
class HostControlsBarComponent {
  public searchTerm = '';
  public selectedSessionId: number | null = null;
  public sessions: readonly SessionEntry[] = [];
  public comparisonWindow: ComparisonWindow = 'since_last_refresh';
  public hideInactive = false;
  public autoRefreshIntervalSeconds: AutoRefreshIntervalSeconds = 0;
  public thresholdPanelOpen = false;
  public loading = false;

  public lastSearchTerm = '';
  public lastSelectedSessionId: number | null = null;
  public lastComparisonWindow: ComparisonWindow = 'since_last_refresh';
  public lastHideInactive = false;
  public lastAutoRefreshIntervalSeconds: AutoRefreshIntervalSeconds = 0;
  public thresholdToggleCount = 0;
  public refreshDataCount = 0;
  public resetBaselineCount = 0;
  public exportCsvCount = 0;

  public handleSearchTermChange(term: string): void {
    this.lastSearchTerm = term;
  }

  public handleSessionSelect(sessionId: number | null): void {
    this.lastSelectedSessionId = sessionId;
  }

  public handleComparisonWindowChange(window: ComparisonWindow): void {
    this.lastComparisonWindow = window;
  }

  public handleHideInactiveChange(hideInactive: boolean): void {
    this.lastHideInactive = hideInactive;
  }

  public handleAutoRefreshIntervalChange(interval: AutoRefreshIntervalSeconds): void {
    this.lastAutoRefreshIntervalSeconds = interval;
  }

  public handleThresholdToggle(): void {
    this.thresholdToggleCount++;
  }

  public handleRefreshData(): void {
    this.refreshDataCount++;
  }

  public handleResetBaseline(): void {
    this.resetBaselineCount++;
  }

  public handleExportCsv(): void {
    this.exportCsvCount++;
  }
}

describe('ControlsBarComponent', () => {
  beforeEach(async () => {
    await TestBed.configureTestingModule({
      imports: [HostControlsBarComponent]
    }).compileComponents();
  });

  it('renders all controls with initial values', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    
    // Set up test data
    hostComponent.sessions = [
      { session_id: 1, username: 'user1' },
      { session_id: 2, username: 'user2' }
    ];
    
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    
    // Check search input
    const searchInput = nativeElement.querySelector('input[aria-label="Filter tables"]');
    expect(searchInput).toBeTruthy();
    expect(searchInput instanceof HTMLInputElement).toBe(true);
    expect((searchInput as HTMLInputElement).value).toBe('');
    
    // Check session selector
    const sessionSelect = nativeElement.querySelector('select[aria-label="Session selector"]');
    expect(sessionSelect).toBeTruthy();
    expect(sessionSelect instanceof HTMLSelectElement).toBe(true);
    expect((sessionSelect as HTMLSelectElement).options.length).toBe(3); // All sessions + 2 user sessions
    
    // Check comparison window selector
    const comparisonSelect = nativeElement.querySelector('select[aria-label="Comparison window"]');
    expect(comparisonSelect).toBeTruthy();
    expect(comparisonSelect instanceof HTMLSelectElement).toBe(true);
    expect((comparisonSelect as HTMLSelectElement).value).toBe('since_last_refresh');
    
    // Check hide inactive checkbox
    const hideInactiveCheckbox = nativeElement.querySelector('input[type="checkbox"]');
    expect(hideInactiveCheckbox).toBeTruthy();
    expect(hideInactiveCheckbox instanceof HTMLInputElement).toBe(true);
    expect((hideInactiveCheckbox as HTMLInputElement).checked).toBe(false);
    
    // Check auto-refresh selector
    const autoRefreshSelect = nativeElement.querySelector('select[aria-label="Auto-refresh interval"]');
    expect(autoRefreshSelect).toBeTruthy();
    expect(autoRefreshSelect instanceof HTMLSelectElement).toBe(true);
    expect((autoRefreshSelect as HTMLSelectElement).value).toBe('0');
    
    // Check action buttons
    const thresholdButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Thresholds'));
    const refreshButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Refresh'));
    const resetButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Reset'));
    const exportButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Export'));
    
    expect(thresholdButton).toBeTruthy();
    expect(refreshButton).toBeTruthy();
    expect(resetButton).toBeTruthy();
    expect(exportButton).toBeTruthy();
  });

  it('emits search term change when search input changes', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const searchInput = nativeElement.querySelector('input[aria-label="Filter tables"]') as HTMLInputElement;
    
    searchInput.value = 'customer';
    searchInput.dispatchEvent(new Event('input'));
    fixture.detectChanges();

    expect(hostComponent.lastSearchTerm).toBe('customer');
  });

  it('emits session selection when session selector changes', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    
    hostComponent.sessions = [
      { session_id: 8, username: 'appuser' }
    ];
    
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const sessionSelect = nativeElement.querySelector('select[aria-label="Session selector"]') as HTMLSelectElement;
    
    sessionSelect.value = '8';
    sessionSelect.dispatchEvent(new Event('change'));
    fixture.detectChanges();

    expect(hostComponent.lastSelectedSessionId).toBe(8);
  });

  it('emits comparison window change when comparison selector changes', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const comparisonSelect = nativeElement.querySelector('select[aria-label="Comparison window"]') as HTMLSelectElement;
    
    comparisonSelect.value = 'since_reset';
    comparisonSelect.dispatchEvent(new Event('change'));
    fixture.detectChanges();

    expect(hostComponent.lastComparisonWindow).toBe('since_reset');
  });

  it('emits hide inactive change when checkbox toggles', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const hideInactiveCheckbox = nativeElement.querySelector('input[type="checkbox"]') as HTMLInputElement;
    
    hideInactiveCheckbox.checked = true;
    hideInactiveCheckbox.dispatchEvent(new Event('change'));
    fixture.detectChanges();

    expect(hostComponent.lastHideInactive).toBe(true);
  });

  it('offers every interval and shows the saved one', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    fixture.componentInstance.autoRefreshIntervalSeconds = 3;
    fixture.detectChanges();

    const autoRefreshSelect = (fixture.nativeElement as HTMLElement)
      .querySelector('select[aria-label="Auto-refresh interval"]') as HTMLSelectElement;
    expect([...autoRefreshSelect.options].map((option) => option.text.trim())).toEqual([
      'Auto-refresh off', 'Every 3 seconds', 'Every 5 seconds', 'Every 10 seconds', 'Every 30 seconds'
    ]);
    expect(autoRefreshSelect.value).toBe('3');
  });

  it('emits auto refresh interval change when auto refresh selector changes', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const autoRefreshSelect = nativeElement.querySelector('select[aria-label="Auto-refresh interval"]') as HTMLSelectElement;
    
    autoRefreshSelect.value = '10';
    autoRefreshSelect.dispatchEvent(new Event('change'));
    fixture.detectChanges();

    expect(hostComponent.lastAutoRefreshIntervalSeconds).toBe(10);
  });

  it('emits threshold toggle when thresholds button clicked', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const thresholdButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Thresholds'));
    
    expect(thresholdButton).toBeTruthy();
    (thresholdButton as HTMLButtonElement).click();
    fixture.detectChanges();

    expect(hostComponent.thresholdToggleCount).toBe(1);
  });

  it('emits refresh data when refresh button clicked', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const refreshButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Refresh'));
    
    expect(refreshButton).toBeTruthy();
    (refreshButton as HTMLButtonElement).click();
    fixture.detectChanges();

    expect(hostComponent.refreshDataCount).toBe(1);
  });

  it('emits reset baseline when reset button clicked', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const resetButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Reset'));
    
    expect(resetButton).toBeTruthy();
    (resetButton as HTMLButtonElement).click();
    fixture.detectChanges();

    expect(hostComponent.resetBaselineCount).toBe(1);
  });

  it('emits export CSV when export button clicked', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const exportButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Export'));
    
    expect(exportButton).toBeTruthy();
    (exportButton as HTMLButtonElement).click();
    fixture.detectChanges();

    expect(hostComponent.exportCsvCount).toBe(1);
  });

  it('disables refresh button when loading', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    hostComponent.loading = true;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const refreshButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Refresh')) as HTMLButtonElement;
    
    expect(refreshButton).toBeTruthy();
    expect(refreshButton.disabled).toBe(true);
  });

  it('sets correct aria-expanded attribute on threshold button', () => {
    const fixture = TestBed.createComponent(HostControlsBarComponent);
    const hostComponent = fixture.componentInstance;
    hostComponent.thresholdPanelOpen = true;
    fixture.detectChanges();

    const nativeElement = fixture.nativeElement as HTMLElement;
    const thresholdButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Thresholds'));
    
    expect(thresholdButton).toBeTruthy();
    if (!(thresholdButton instanceof HTMLButtonElement)) {
      throw new TypeError('Expected thresholdButton on the page.');
    }
    expect(thresholdButton.getAttribute('aria-expanded')).toBe('true');
  });

  describe('event handler edge cases', () => {
    it('does not emit when search input target is not HTMLInputElement', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const searchInput = nativeElement.querySelector('input[aria-label="Filter tables"]') as HTMLInputElement;
      
      // Create a mock event with non-HTMLInputElement target using proper Event constructor
      const mockEvent = new Event('input');
      Object.defineProperty(mockEvent, 'target', {
        value: {},
        writable: false
      });
      
      searchInput.dispatchEvent(mockEvent);
      fixture.detectChanges();

      expect(hostComponent.lastSearchTerm).toBe('');
    });

    it('does not emit when comparison window target is not HTMLSelectElement', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const comparisonSelect = nativeElement.querySelector('select[aria-label="Comparison window"]') as HTMLSelectElement;
      
      // Create a mock event with non-HTMLSelectElement target using proper Event constructor
      const mockEvent = new Event('change');
      Object.defineProperty(mockEvent, 'target', {
        value: {},
        writable: false
      });
      
      comparisonSelect.dispatchEvent(mockEvent);
      fixture.detectChanges();

      expect(hostComponent.lastComparisonWindow).toBe('since_last_refresh');
    });

    it('does not emit when hide inactive target is not HTMLInputElement', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const hideInactiveCheckbox = nativeElement.querySelector('input[type="checkbox"]') as HTMLInputElement;
      
      // Create a mock event with non-HTMLInputElement target using proper Event constructor
      const mockEvent = new Event('change');
      Object.defineProperty(mockEvent, 'target', {
        value: {},
        writable: false
      });
      
      hideInactiveCheckbox.dispatchEvent(mockEvent);
      fixture.detectChanges();

      expect(hostComponent.lastHideInactive).toBe(false);
    });

    it('does not emit when auto refresh target is not HTMLSelectElement', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const autoRefreshSelect = nativeElement.querySelector('select[aria-label="Auto-refresh interval"]') as HTMLSelectElement;
      
      // Create a mock event with non-HTMLSelectElement target using proper Event constructor
      const mockEvent = new Event('change');
      Object.defineProperty(mockEvent, 'target', {
        value: {},
        writable: false
      });
      
      autoRefreshSelect.dispatchEvent(mockEvent);
      fixture.detectChanges();

      expect(hostComponent.lastAutoRefreshIntervalSeconds).toBe(0);
    });

    it('ignores invalid auto refresh interval values', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const autoRefreshSelect = nativeElement.querySelector('select[aria-label="Auto-refresh interval"]') as HTMLSelectElement;
      
      // Set an invalid value
      autoRefreshSelect.value = '15';
      autoRefreshSelect.dispatchEvent(new Event('change'));
      fixture.detectChanges();

      expect(hostComponent.lastAutoRefreshIntervalSeconds).toBe(0);
    });

    it('ignores non-numeric auto refresh interval values', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const autoRefreshSelect = nativeElement.querySelector('select[aria-label="Auto-refresh interval"]') as HTMLSelectElement;
      
      // Set a non-numeric value
      autoRefreshSelect.value = 'invalid';
      autoRefreshSelect.dispatchEvent(new Event('change'));
      fixture.detectChanges();

      expect(hostComponent.lastAutoRefreshIntervalSeconds).toBe(0);
    });
  });

  describe('accessibility', () => {
    it('has proper ARIA attributes', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      
      // Check for proper labels
      expect(nativeElement.querySelector('header[aria-label="Monitor controls"]')).toBeTruthy();
      expect(nativeElement.querySelector('span.sr-only')).toBeTruthy(); // Screen reader only text
      
      // Check button controls
      const thresholdButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Thresholds'));
      expect(thresholdButton?.getAttribute('aria-controls')).toBe('threshold-panel');
      
      // Check form controls have proper labels
      expect(nativeElement.querySelector('input[aria-label="Filter tables"]')).toBeTruthy();
      expect(nativeElement.querySelector('select[aria-label="Session selector"]')).toBeTruthy();
      expect(nativeElement.querySelector('select[aria-label="Comparison window"]')).toBeTruthy();
      expect(nativeElement.querySelector('select[aria-label="Auto-refresh interval"]')).toBeTruthy();
    });

    it('has proper button states', () => {
      const fixture = TestBed.createComponent(HostControlsBarComponent);
      const hostComponent = fixture.componentInstance;
      hostComponent.thresholdPanelOpen = false;
      hostComponent.loading = false;
      fixture.detectChanges();

      const nativeElement = fixture.nativeElement as HTMLElement;
      const thresholdButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Thresholds'));
      const refreshButton = [...nativeElement.querySelectorAll('button')].find(button => button.textContent.includes('Refresh'));
      
      expect(thresholdButton?.getAttribute('aria-expanded')).toBe('false');
      expect(refreshButton?.hasAttribute('disabled')).toBe(false);
    });
  });
});
