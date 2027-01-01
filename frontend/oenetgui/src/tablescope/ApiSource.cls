/* Asks a TableScope server. The window stays usable meanwhile, because .NET waits for the answer.
   Replies need a running .NET message loop, which the app has */

USING System.Net.DownloadStringCompletedEventArgs.
USING System.Net.HttpWebResponse.
USING System.Net.WebClient.
USING System.Net.WebException.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ApiSource IMPLEMENTS IDataSource:

    DEFINE PRIVATE VARIABLE cBaseUrl AS CHARACTER NO-UNDO.

    DEFINE PUBLIC PROPERTY TimeoutMs AS INTEGER NO-UNDO INITIAL 10000
        GET.
        SET.

    CONSTRUCTOR PUBLIC ApiSource ( INPUT pcBaseUrl AS CHARACTER ):
        cBaseUrl = pcBaseUrl.
    END CONSTRUCTOR.

    METHOD PUBLIC VOID Send
        ( INPUT poRequest AS Request,
          INPUT poHandler AS IReplyHandler ):
        /* Keeps itself alive until the answer is there */
        NEW ApiCall(BuildUrl(poRequest), THIS-OBJECT:TimeoutMs, poRequest, poHandler).
    END METHOD.

    METHOD PUBLIC CHARACTER BuildUrl ( INPUT poRequest AS Request ):

        DEFINE VARIABLE cPath  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cQuery AS CHARACTER NO-UNDO.

        CASE poRequest:Kind:
            WHEN "sessions" OR WHEN "indexes" OR WHEN "stats" OR WHEN "baseline" THEN
                cPath = SUBSTITUTE("/databases/&1/&2", System.Uri:EscapeDataString(poRequest:DatabaseId),
                    (IF poRequest:Kind EQ "baseline" THEN "stats" ELSE poRequest:Kind)).
            OTHERWISE
                cPath = "/" + poRequest:Kind.
        END CASE.
        IF poRequest:Kind EQ "stats" OR poRequest:Kind EQ "baseline" THEN DO:
            IF poRequest:SessionId NE ? THEN
                cQuery = "&session_id=" + STRING(poRequest:SessionId).
            IF poRequest:Indexes THEN
                cQuery = cQuery + "&indexes=true".
            IF cQuery NE "" THEN
                cPath = cPath + "?" + SUBSTRING(cQuery, 2).
        END.

        RETURN RIGHT-TRIM(cBaseUrl, "/") + "/api" + cPath.

    END METHOD.

END CLASS.
