import { HttpClient } from '@angular/common/http';
import { Injectable, inject } from '@angular/core';
import { map, timeout } from 'rxjs/operators';
import type { Observable } from 'rxjs';

import { ConfigService } from './config.service';
import type { DatabaseEntry } from './database-store.service';
import type { SessionEntry } from './session-store.service';

export interface HealthResponse {
  status: string;
  version: string;
  timestamp: string;
}

export interface DatabasesResponse {
  databases: DatabaseEntry[];
  // Those that the server knows but cannot read now. Older servers do not send it
  unavailable_db_ids?: string[];
}

export interface SessionsResponse {
  sessions: SessionEntry[];
}

export interface TableStatsResponseRow {
  table_name: string;
  reads: number;
  creates: number;
  updates: number;
  deletes: number;
  // False if the database does not count the activity of this table. The counters are 0 then
  counted?: boolean;
}

export interface TableStatsResponse {
  timestamp: string;
  // When the counters last started at zero
  counting_since?: string;
  // The start of the session that the counters belong to, if they are of one session
  session_started_at?: string;
  tables: TableStatsResponseRow[];
}

// Without a complete list, an answer does not say what is gone, so it counts as a failed request
function requireList<Name extends string, Response extends Record<Name, unknown[]>>(
  name: Name,
  hasId: (entry: Record<string, unknown>) => boolean
): (response: Response) => Response {
  return (response) => {
    const list: unknown = (response as Partial<Response> | null)?.[name];
    if (!Array.isArray(list) || list.some((entry: unknown) => typeof entry !== 'object' || entry === null || !hasId({ ...entry }))) {
      throw new TypeError(`The answer has no usable list of ${name}.`);
    }
    return response;
  };
}

const requireDatabaseList = requireList<'databases', DatabasesResponse>('databases', ({ db_id }) => typeof db_id === 'string' && db_id !== '');

function requireDatabases(response: DatabasesResponse): DatabasesResponse {
  const unavailable: unknown = requireDatabaseList(response).unavailable_db_ids;
  if (unavailable !== undefined && !(Array.isArray(unavailable) && unavailable.every((id) => typeof id === 'string' && id !== ''))) {
    throw new TypeError('The answer has no usable list of unavailable databases.');
  }
  return response;
}

const requireSessions = requireList<'sessions', SessionsResponse>(
  'sessions',
  ({ session_id }) => typeof session_id === 'number' && Number.isInteger(session_id) && session_id > 0
);

@Injectable({
  providedIn: 'root'
})
export class ApiService {
  private readonly httpClient = inject(HttpClient);
  private readonly configService = inject(ConfigService);

  public checkHealth(serverBaseUrl: string): Observable<HealthResponse> {
    const url = this.buildUrl(serverBaseUrl, '/health');
    return this.httpClient.get<HealthResponse>(url).pipe(timeout(10_000));
  }

  public getDatabases(serverBaseUrl: string): Observable<DatabasesResponse> {
    const url = this.buildUrl(serverBaseUrl, '/databases');
    return this.httpClient.get<DatabasesResponse>(url).pipe(timeout(10_000), map(requireDatabases));
  }

  public getSessions(serverBaseUrl: string, databaseId: string): Observable<SessionsResponse> {
    const encodedDatabaseId = encodeURIComponent(databaseId);
    const url = this.buildUrl(serverBaseUrl, `/databases/${encodedDatabaseId}/sessions`);
    return this.httpClient.get<SessionsResponse>(url).pipe(timeout(10_000), map(requireSessions));
  }

  public getTableStats(serverBaseUrl: string, databaseId: string, sessionId: number | null = null): Observable<TableStatsResponse> {
    const encodedDatabaseId = encodeURIComponent(databaseId);
    const statsPath = `/databases/${encodedDatabaseId}/stats`;
    const querySuffix = sessionId === null ? '' : `?session_id=${encodeURIComponent(String(sessionId))}`;
    const url = this.buildUrl(serverBaseUrl, `${statsPath}${querySuffix}`);
    return this.httpClient.get<TableStatsResponse>(url).pipe(timeout(10_000));
  }

  // The configured API base sits between the server's address and the endpoint
  private buildUrl(serverBaseUrl: string, endpointPath: string): string {
    return `${serverBaseUrl.replace(/\/$/u, '')}${this.configService.config().apiBase}${endpointPath}`;
  }
}
