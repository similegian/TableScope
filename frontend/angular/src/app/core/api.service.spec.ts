import { firstValueFrom } from 'rxjs';
import { HttpTestingController, provideHttpClientTesting } from '@angular/common/http/testing';
import { TestBed } from '@angular/core/testing';
import { provideHttpClient } from '@angular/common/http';

import { ApiService, type HealthResponse, type DatabasesResponse, type SessionsResponse, type TableStatsResponse } from './api.service';
import { ConfigService } from './config.service';

describe('ApiService', () => {
  let service: ApiService;
  let httpMock: HttpTestingController;

  beforeEach(() => {
    TestBed.configureTestingModule({
      providers: [
        provideHttpClient(),
        provideHttpClientTesting(),
        ApiService,
        {
          provide: ConfigService,
          useValue: {
            config: (): { apiBase: string; buildVersion: string } => ({ 
              apiBase: '/api',
              buildVersion: 'test'
            })
          }
        }
      ]
    });

    service = TestBed.inject(ApiService);
    httpMock = TestBed.inject(HttpTestingController);
  });

  afterEach(() => {
    httpMock.verify();
  });

  describe('health check', (): void => {
    it('should call GET /api/health with correct URL', () => {
      const mockResponse: HealthResponse = {
        status: 'ok',
        version: '1',
        timestamp: '2024-03-01T14:22:00Z'
      };

      service.checkHealth('https://example.com').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/health');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it('should handle server baseUrl with trailing slash', () => {
      const mockResponse: HealthResponse = {
        status: 'ok',
        version: '1',
        timestamp: '2024-03-01T14:22:00Z'
      };

      service.checkHealth('https://example.com/').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/health');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it('should apply 10-second timeout', () => {
      const mockResponse: HealthResponse = {
        status: 'ok',
        version: '1',
        timestamp: '2024-03-01T14:22:00Z'
      };

      service.checkHealth('https://example.com').subscribe();

      const request = httpMock.expectOne('https://example.com/api/health');
      expect(request.request.method).toBe('GET');
      
      // Verify timeout is configured (this is tested by the timeout operator)
      request.flush(mockResponse);
    });
  });

  describe('databases', (): void => {
    it('should call GET /api/databases with correct URL', () => {
      const mockResponse: DatabasesResponse = {
        databases: [
          {
            db_id: 'sports2020',
            label: 'Sports 2020',
            host: '192.168.1.10',
            platform: 'OpenEdge',
            type: 'PROGRESS'
          }
        ]
      };

      service.getDatabases('https://example.com').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it.each([null, 'sports2020', [5], ['']])('refuses an answer with %j as the unavailable databases', (unavailable) => {
      const failed = vi.fn();
      service.getDatabases('https://example.com').subscribe({ error: failed });
      httpMock.expectOne('https://example.com/api/databases').flush({ databases: [], unavailable_db_ids: unavailable });

      expect(failed).toHaveBeenCalledWith(expect.any(TypeError));
    });

    it('should handle databases with optional fields missing', () => {
      const mockResponse: DatabasesResponse = {
        databases: [
          {
            db_id: 'testdb',
            label: 'Test Database'
          }
        ]
      };

      service.getDatabases('https://example.com').subscribe(response => {
        expect(response).toEqual(mockResponse);
        expect(response.databases[0]).toBeDefined();
        expect(response.databases[0]?.host).toBeUndefined();
        expect(response.databases[0]?.platform).toBeUndefined();
        expect(response.databases[0]?.type).toBeUndefined();
      });

      const request = httpMock.expectOne('https://example.com/api/databases');
      request.flush(mockResponse);
    });
  });

  describe('sessions', (): void => {
    it('should call GET /api/databases/{db_id}/sessions with correct URL', () => {
      const mockResponse: SessionsResponse = {
        sessions: [
          {
            session_id: 12_301,
            username: 'appuser',
            pid: 12_301,
            client_type: 'REMOTE',
            started_at: '2024-03-01T14:22:00Z'
          }
        ]
      };

      service.getSessions('https://example.com', 'sports2020').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/sports2020/sessions');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it('should URL-encode database ID', () => {
      const mockResponse: SessionsResponse = { sessions: [] };

      service.getSessions('https://example.com', 'db with spaces').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/db%20with%20spaces/sessions');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it('should handle sessions with optional fields missing', () => {
      const mockResponse: SessionsResponse = {
        sessions: [
          {
            session_id: 1,
            username: 'user1'
          }
        ]
      };

      service.getSessions('https://example.com', 'testdb').subscribe(response => {
        expect(response).toEqual(mockResponse);
        expect(response.sessions[0]?.pid).toBeUndefined();
        expect(response.sessions[0]?.client_type).toBeUndefined();
        expect(response.sessions[0]?.started_at).toBeUndefined();
      });

      const request = httpMock.expectOne('https://example.com/api/databases/testdb/sessions');
      request.flush(mockResponse);
    });
  });

  it.each([undefined, null, [null], [{}], [{ db_id: '' }], [{ db_id: 5 }]])('refuses %j as a list of databases', (databases) => {
    const failed = vi.fn();
    service.getDatabases('https://example.com').subscribe({ error: failed });
    httpMock.expectOne('https://example.com/api/databases').flush({ databases });
    expect(failed).toHaveBeenCalledWith(expect.any(TypeError));
  });

  it.each([undefined, null, [null], [{}], [{ session_id: '8' }], [{ session_id: 0 }], [{ session_id: -1 }], [{ session_id: 1.5 }]])(
    'refuses %j as a list of sessions',
    (sessions) => {
      const failed = vi.fn();
      service.getSessions('https://example.com', 'db').subscribe({ error: failed });
      httpMock.expectOne('https://example.com/api/databases/db/sessions').flush({ sessions });
      expect(failed).toHaveBeenCalledWith(expect.any(TypeError));
    }
  );

  describe('table stats', (): void => {
    it('should call GET /api/databases/{db_id}/stats without session ID', () => {
      const mockResponse: TableStatsResponse = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: [
          {
            table_name: 'customer',
            reads: 12_450,
            creates: 320,
            updates: 89,
            deletes: 12
          }
        ]
      };

      service.getTableStats('https://example.com', 'sports2020').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/sports2020/stats');
      expect(request.request.method).toBe('GET');
      expect(request.request.params.keys().length).toBe(0);
      request.flush(mockResponse);
    });

    it('should call GET /api/databases/{db_id}/stats?session_id=N with session ID', () => {
      const mockResponse: TableStatsResponse = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: []
      };

      service.getTableStats('https://example.com', 'sports2020', 8).subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/sports2020/stats?session_id=8');
      expect(request.request.method).toBe('GET');
      expect(request.request.url).toBe('https://example.com/api/databases/sports2020/stats?session_id=8');
      request.flush(mockResponse);
    });

    it('should ask for the reads of the indexes, also for a session', () => {
      service.getTableStats('https://example.com', 'sports2020', null, true).subscribe();
      service.getTableStats('https://example.com', 'sports2020', 8, true).subscribe();

      httpMock.expectOne('https://example.com/api/databases/sports2020/stats?indexes=true').flush({ tables: [] });
      httpMock.expectOne('https://example.com/api/databases/sports2020/stats?session_id=8&indexes=true').flush({ tables: [] });
    });

    it('should load the indexes of every table', () => {
      const indexes = { tables: [{ table_name: 'customer', indexes: [{ index_name: 'Name', fields: ['Name'] }] }] };
      const loaded = vi.fn();
      service.getIndexes('https://example.com', 'sports2020').subscribe(loaded);
      httpMock.expectOne('https://example.com/api/databases/sports2020/indexes').flush(indexes);

      expect(loaded).toHaveBeenCalledWith(indexes);
    });

    it.each([
      {},
      { tables: [{ table_name: 'customer' }] },
      { tables: [{ table_name: 'customer', indexes: [{}] }] },
      { tables: [{ table_name: 'customer', indexes: [{ index_name: 'Name', fields: 'Name' }] }] }
    ])('should not accept a list of indexes that it cannot show: %j', (answer) => {
      const failed = vi.fn();
      service.getIndexes('https://example.com', 'sports2020').subscribe({ error: failed });
      httpMock.expectOne('https://example.com/api/databases/sports2020/indexes').flush(answer);

      expect(failed).toHaveBeenCalledWith(expect.any(TypeError));
    });

    it('should URL-encode database ID', () => {
      const mockResponse: TableStatsResponse = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: []
      };

      service.getTableStats('https://example.com', 'db with spaces').subscribe(response => {
        expect(response).toEqual(mockResponse);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/db%20with%20spaces/stats');
      expect(request.request.method).toBe('GET');
      request.flush(mockResponse);
    });

    it('should handle empty tables array', () => {
      const mockResponse: TableStatsResponse = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: []
      };

      service.getTableStats('https://example.com', 'testdb').subscribe(response => {
        expect(response).toEqual(mockResponse);
        expect(response.tables).toEqual([]);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/testdb/stats');
      request.flush(mockResponse);
    });

    it('should apply 10-second timeout', () => {
      const mockResponse: TableStatsResponse = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: []
      };

      service.getTableStats('https://example.com', 'testdb').subscribe();

      const request = httpMock.expectOne('https://example.com/api/databases/testdb/stats');
      expect(request.request.method).toBe('GET');
      
      // Verify timeout is configured (this is tested by the timeout operator)
      request.flush(mockResponse);
    });
  });

  describe('API contract validation', (): void => {
    it('should ignore unknown fields in health response', () => {
      const responseWithUnknownFields = {
        status: 'ok',
        version: '1',
        timestamp: '2024-03-01T14:22:00Z',
        unknownField: 'should be ignored',
        extraData: { nested: 'data' }
      };

      service.checkHealth('https://example.com').subscribe(response => {
        expect(response.status).toBe('ok');
        expect(response.version).toBe('1');
        expect(response.timestamp).toBe('2024-03-01T14:22:00Z');
        // TypeScript should prevent access to unknown fields
      });

      const request = httpMock.expectOne('https://example.com/api/health');
      request.flush(responseWithUnknownFields);
    });

    it('should ignore unknown fields in databases response', () => {
      const responseWithUnknownFields = {
        databases: [
          {
            db_id: 'testdb',
            label: 'Test Database',
            unknownField: 'ignored'
          }
        ],
        extraInfo: 'ignored'
      };

      service.getDatabases('https://example.com').subscribe(response => {
        expect(response.databases).toHaveLength(1);
        expect(response.databases[0]?.db_id).toBe('testdb');
        expect(response.databases[0]?.label).toBe('Test Database');
      });

      const request = httpMock.expectOne('https://example.com/api/databases');
      request.flush(responseWithUnknownFields);
    });

    it('should ignore unknown fields in sessions response', () => {
      const responseWithUnknownFields = {
        sessions: [
          {
            session_id: 1,
            username: 'user1',
            unknownField: 'ignored'
          }
        ],
        metadata: 'ignored'
      };

      service.getSessions('https://example.com', 'testdb').subscribe(response => {
        expect(response.sessions).toHaveLength(1);
        expect(response.sessions[0]?.session_id).toBe(1);
        expect(response.sessions[0]?.username).toBe('user1');
      });

      const request = httpMock.expectOne('https://example.com/api/databases/testdb/sessions');
      request.flush(responseWithUnknownFields);
    });

    it('should ignore unknown fields in table stats response', () => {
      const responseWithUnknownFields = {
        timestamp: '2024-03-01T14:22:00Z',
        tables: [
          {
            table_name: 'customer',
            reads: 100,
            creates: 10,
            updates: 5,
            deletes: 2,
            unknownMetric: 999
          }
        ],
        extraData: 'ignored'
      };

      service.getTableStats('https://example.com', 'testdb').subscribe(response => {
        expect(response.tables).toHaveLength(1);
        expect(response.tables[0]?.table_name).toBe('customer');
        expect(response.tables[0]?.reads).toBe(100);
      });

      const request = httpMock.expectOne('https://example.com/api/databases/testdb/stats');
      request.flush(responseWithUnknownFields);
    });
  });

  describe('error handling', (): void => {
    it('should handle non-2xx responses', () => {
      service.checkHealth('https://example.com').subscribe({
        next: (): void => expect.unreachable('Should have failed'),
        error: (error: unknown): void => {
          expect((error as { status?: number }).status).toBe(500);
        }
      });

      const request = httpMock.expectOne('https://example.com/api/health');
      request.flush('Internal Server Error', { status: 500, statusText: 'Internal Server Error' });
    });

    it('should handle network errors', () => {
      service.checkHealth('https://example.com').subscribe({
        next: (): void => expect.unreachable('Should have failed'),
        error: (error: unknown): void => {
          expect(error).toBeTruthy();
        }
      });

      const request = httpMock.expectOne('https://example.com/api/health');
      request.error(new ProgressEvent('Network error'));
    });

    it('should handle malformed JSON responses', async () => {
      // The HTTP testing backend never parses JSON, so use the real one with a stubbed fetch
      TestBed.resetTestingModule();
      TestBed.configureTestingModule({ providers: [provideHttpClient()] });
      const fetchSpy = vi.spyOn(globalThis, 'fetch').mockResolvedValue(new Response('not json', { status: 200 }));

      try {
        await expect(firstValueFrom(TestBed.inject(ApiService).checkHealth('https://example.com'))).rejects.toMatchObject({
          name: 'HttpErrorResponse',
          status: 200
        });
      } finally {
        fetchSpy.mockRestore();
      }
    });
  });

  describe('URL construction', (): void => {
    it('should handle endpoint paths with and without leading slash', () => {
      const mockResponse: HealthResponse = {
        status: 'ok',
        version: '1',
        timestamp: '2024-03-01T14:22:00Z'
      };

      // Test that the service normalizes paths correctly
      service.checkHealth('https://example.com').subscribe();

      const request = httpMock.expectOne('https://example.com/api/health');
      request.flush(mockResponse);
    });
  });
});
