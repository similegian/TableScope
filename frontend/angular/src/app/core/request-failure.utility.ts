import { HttpErrorResponse } from '@angular/common/http';
import { TimeoutError } from 'rxjs';

// Says what went wrong with a request, because each cause needs something else to be done
export function describeRequestFailure(error: unknown): string {
  if (error instanceof TimeoutError) {
    return 'The server did not answer in time.';
  }

  // A success status means that the answer was not JSON
  if (!(error instanceof HttpErrorResponse) || (error.status >= 200 && error.status < 300)) {
    return 'The server sent an answer that the app does not understand.';
  }

  switch (error.status) {
    // The browser does not say which of the two it is
    case 0: {
      return 'The server cannot be reached, or it does not allow this app.';
    }
    case 404: {
      return 'The server does not know this address or database (404).';
    }
    default: {
      return `The server answered with an error (${String(error.status)}).`;
    }
  }
}
