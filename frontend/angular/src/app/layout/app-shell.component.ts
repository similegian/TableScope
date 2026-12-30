import { Component, inject } from '@angular/core';
import { RouterLink, RouterLinkActive, RouterOutlet } from '@angular/router';

import { AppFooterComponent } from './app-footer.component';
import { AppHeaderComponent } from './app-header.component';
import { PersistenceService } from '../core/persistence.service';
import { StartupNavigationService } from '../core/startup-navigation.service';
import { UnifiedErrorComponent } from '../shared/unified-error/unified-error.component';

@Component({
  selector: 'app-shell',
  imports: [AppHeaderComponent, RouterLink, RouterLinkActive, RouterOutlet, AppFooterComponent, UnifiedErrorComponent],
  templateUrl: './app-shell.component.html',
  styleUrl: './app-shell.component.css'
})
export class AppShellComponent {
  protected readonly persistenceService = inject(PersistenceService);
  protected readonly startupNavigation = inject(StartupNavigationService);
}
