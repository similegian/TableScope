/* Answers requests in the form of docs/api-contract.md. The reply may come before Send ends, or later */

INTERFACE tablescope.IDataSource:

    METHOD PUBLIC VOID Send
        ( INPUT poRequest AS tablescope.Request,
          INPUT poHandler AS tablescope.IReplyHandler ).

END INTERFACE.
