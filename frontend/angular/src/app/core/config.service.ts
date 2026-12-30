import { HttpClient } from '@angular/common/http';
import { Injectable, inject, signal } from '@angular/core';
import { firstValueFrom, of } from 'rxjs';
import { catchError } from 'rxjs/operators';
import { buildCommit } from '../environments/build-commit';
import { VERSION } from '../environments/version';
import { environment } from '../environments/environment';

export interface AppConfig {
  apiBase: string;
  buildVersion: string;
}

const DEFAULT_API_BASE = '/api';

// Returns the path with a leading and no trailing slash, so '/' means that there is no prefix
function normalizeApiBase(value: unknown): string {
  const path = typeof value === 'string' ? value.trim() : '';
  return path === '' ? DEFAULT_API_BASE : `/${path}`.replace(/^\/+/u, '/').replace(/\/+$/u, '');
}

@Injectable({
  providedIn: 'root'
})
export class ConfigService {
  private readonly httpClient = inject(HttpClient);

  private readonly configState = signal<AppConfig>({
    apiBase: DEFAULT_API_BASE,
    buildVersion: VERSION
  });

  public readonly config = this.configState.asReadonly();
  // Shown below the version. Blank if there is nothing to say
  public readonly buildDetails = [environment.development ? 'dev' : '', buildCommit].filter((part) => part !== '').join(' · ');

  public async load(): Promise<void> {
    const config = await firstValueFrom(
      this.httpClient.get<Partial<AppConfig>>('assets/config.json').pipe(
        catchError(() => of<Partial<AppConfig>>({}))
      )
    );

    this.configState.set({
      apiBase: normalizeApiBase(config.apiBase),
      buildVersion: VERSION
    });
  }
}
