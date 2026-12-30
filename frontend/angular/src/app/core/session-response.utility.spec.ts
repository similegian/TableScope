import { getSessionsFromResponse } from './session-response.utility';
import type { SessionsResponse } from './api.service';

describe('session-response.utility', () => {
  it('keeps sessions with a valid id, also without a username', () => {
    const response = {
      sessions: [
        {
          session_id: 1,
          username: 'user1'
        },
        {
          session_id: 2,
          username: 'user2'
        },
        {
          session_id: -1, // Invalid: negative ID
          username: 'invalid1'
        },
        {
          session_id: 3.5, // Invalid: not integer
          username: 'invalid2'
        },
        {
          session_id: 4,
          username: ''
        },
        { session_id: 5 },
        { session_id: 6, username: null },
        null
      ]
    } as unknown as SessionsResponse;

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([
      {
        session_id: 1,
        username: 'user1'
      },
      {
        session_id: 2,
        username: 'user2'
      },
      { session_id: 4, username: '' },
      { session_id: 5, username: '' },
      { session_id: 6, username: '' }
    ]);
  });

  it('returns empty array when sessions is not an array', () => {
    const response = {
      sessions: null
    } as unknown as SessionsResponse;

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([]);
  });

  it('returns empty array when sessions is undefined', () => {
    const response = {} as SessionsResponse;

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([]);
  });

  it('returns empty array when sessions is an empty array', () => {
    const response: SessionsResponse = {
      sessions: []
    };

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([]);
  });

  it('handles sessions with zero ID (valid)', () => {
    const response: SessionsResponse = {
      sessions: [
        {
          session_id: 0,
          username: 'system'
        }
      ]
    };

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([
      {
        session_id: 0,
        username: 'system'
      }
    ]);
  });

  it('filters out sessions with NaN ID', () => {
    const response: SessionsResponse = {
      sessions: [
        {
          session_id: Number.NaN,
          username: 'invalid'
        },
        {
          session_id: 1,
          username: 'valid'
        }
      ]
    };

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([
      {
        session_id: 1,
        username: 'valid'
      }
    ]);
  });

  it('filters out sessions with Infinity ID', () => {
    const response: SessionsResponse = {
      sessions: [
        {
          session_id: Infinity,
          username: 'invalid'
        },
        {
          session_id: 1,
          username: 'valid'
        }
      ]
    };

    const result = getSessionsFromResponse(response);

    expect(result).toEqual([
      {
        session_id: 1,
        username: 'valid'
      }
    ]);
  });
});
