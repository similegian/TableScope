import { HttpErrorResponse } from '@angular/common/http';
import { NEVER, firstValueFrom, of } from 'rxjs';
import { catchError, timeout } from 'rxjs/operators';

import { describeRequestFailure } from './request-failure.utility';

describe('describeRequestFailure', () => {
  it.each([
    ['no connection', new HttpErrorResponse({ status: 0 }), 'The server cannot be reached, or it does not allow this app.'],
    ['an unknown address', new HttpErrorResponse({ status: 404 }), 'The server does not know this address or database (404).'],
    ['an error of the server', new HttpErrorResponse({ status: 500 }), 'The server answered with an error (500).'],
    ['an answer that is not JSON', new HttpErrorResponse({ status: 200 }), 'The server sent an answer that the app does not understand.'],
    ['an answer without the data', new TypeError('Invalid stats response.'), 'The server sent an answer that the app does not understand.']
  ])('tells %s from other failures', (_case, error, description) => {
    expect(describeRequestFailure(error)).toBe(description);
  });

  it('tells no answer in time from other failures', async () => {
    const description = await firstValueFrom(NEVER.pipe(timeout(1), catchError((error: unknown) => of(describeRequestFailure(error)))));

    expect(description).toBe('The server did not answer in time.');
  });
});
