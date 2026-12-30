import { provideHttpClientTesting, HttpTestingController } from '@angular/common/http/testing';
import { ApplicationInitStatus } from '@angular/core';
import { TestBed } from '@angular/core/testing';

import { appConfig } from './app.config';

describe('appConfig', () => {
  it('loads the configuration before contacting the saved server', async () => {
    globalThis.localStorage.clear();
    globalThis.localStorage.setItem(
      'tablescope.servers',
      JSON.stringify([{ id: 'server-1', name: 'Local', baseUrl: 'http://localhost:3001', description: '' }])
    );
    globalThis.localStorage.setItem('tablescope.lastServerId', JSON.stringify('server-1'));

    TestBed.configureTestingModule({ providers: [...appConfig.providers, provideHttpClientTesting()] });
    const initStatus = TestBed.inject(ApplicationInitStatus);
    const http = TestBed.inject(HttpTestingController);

    http.expectNone('http://localhost:3001/api/health');
    http.expectOne('assets/config.json').flush({ apiBase: '/TableScope/web/api' });

    // The app must not wait for the server either, or a slow one leaves the page blank
    await initStatus.donePromise;
    http.expectOne('http://localhost:3001/TableScope/web/api/health');
  });
});
