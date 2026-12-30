import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';

import { VERSION } from '../environments/version';
import { ApiService } from './api.service';
import { ConfigService } from './config.service';

describe('ConfigService', () => {
  let service: ConfigService;
  let http: HttpTestingController;

  async function load(body: object | string, status = 200): Promise<void> {
    const loaded = service.load();
    http.expectOne('assets/config.json').flush(body, { status, statusText: 'status' });
    await loaded;
  }

  beforeEach(() => {
    TestBed.configureTestingModule({ providers: [provideHttpClientTesting()] });
    service = TestBed.inject(ConfigService);
    http = TestBed.inject(HttpTestingController);
  });

  it.each([
    { apiBase: '/TableScope/web/api', used: '/TableScope/web/api', why: 'as given' },
    { apiBase: '  web/api/ ', used: '/web/api', why: 'with its slashes and spaces tidied' },
    { apiBase: '/', used: '', why: 'as no prefix at all' },
    { apiBase: '', used: '/api', why: 'as the default when blank' },
    { apiBase: undefined, used: '/api', why: 'as the default when missing' },
    { apiBase: 123, used: '/api', why: 'as the default when it is not text' }
  ])('uses the API base $apiBase $why', async ({ apiBase, used }) => {
    await load({ apiBase });
    expect(service.config().apiBase).toBe(used);

    TestBed.inject(ApiService).checkHealth('http://localhost:3001/').subscribe();
    http.expectOne(`http://localhost:3001${used}/health`);
  });

  it.each([404, 500])('starts with the defaults when the file cannot be loaded (%i)', async (status) => {
    await load('error', status);
    expect(service.config()).toEqual({ apiBase: '/api', buildVersion: VERSION });
  });

  it('marks a development build', () => {
    expect(service.buildDetails).toBe('dev');
  });

  it('takes the build version from the app, not from the file', async () => {
    await load({ buildVersion: '9.9.9' });
    expect(service.config().buildVersion).toBe(VERSION);
  });
});
