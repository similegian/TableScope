import { getSessionsFromResponse } from './session-response.utility';
import type { SessionsResponse } from './api.service';

describe('session-response.utility', () => {
  it('leaves the username blank when the database does not know it', () => {
    const response = {
      sessions: [{ session_id: 1, username: 'system' }, { session_id: 4, username: '' }, { session_id: 5 }, { session_id: 6, username: null }]
    } as unknown as SessionsResponse;

    expect(getSessionsFromResponse(response)).toEqual([
      { session_id: 1, username: 'system' },
      { session_id: 4, username: '' },
      { session_id: 5, username: '' },
      { session_id: 6, username: '' }
    ]);
  });
});
