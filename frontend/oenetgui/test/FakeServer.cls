/* Answers when the test says so. Also finds itself for every server */

USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS FakeServer IMPLEMENTS ISourceFinder, IDataSource:

    DEFINE PRIVATE VARIABLE oRequests AS Request       NO-UNDO EXTENT 100.
    DEFINE PRIVATE VARIABLE oHandlers AS IReplyHandler NO-UNDO EXTENT 100.
    DEFINE PRIVATE VARIABLE lAnswered AS LOGICAL       NO-UNDO EXTENT 100.
    DEFINE PRIVATE VARIABLE iCount    AS INTEGER       NO-UNDO.

    DEFINE PUBLIC PROPERTY AskedServer AS CHARACTER NO-UNDO GET. PRIVATE SET.

    METHOD PUBLIC IDataSource FindSource ( INPUT pcServerId AS CHARACTER ):
        THIS-OBJECT:AskedServer = pcServerId.
        RETURN THIS-OBJECT.
    END METHOD.

    METHOD PUBLIC VOID Send ( INPUT poRequest AS Request, INPUT poHandler AS IReplyHandler ):
        ASSIGN
            iCount            = iCount + 1
            oRequests[iCount] = poRequest
            oHandlers[iCount] = poHandler.
    END METHOD.

    /* How often it was asked for this */
    METHOD PUBLIC INTEGER CountAsked ( INPUT pcKind AS CHARACTER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DEFINE VARIABLE n AS INTEGER NO-UNDO.
        DO i = 1 TO iCount:
            IF oRequests[i]:Kind EQ pcKind THEN n = n + 1.
        END.
        RETURN n.
    END METHOD.

    METHOD PUBLIC Request GetLastRequest ( INPUT pcKind AS CHARACTER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = iCount TO 1 BY -1:
            IF oRequests[i]:Kind EQ pcKind THEN RETURN oRequests[i].
        END.
        UNDO, THROW NEW Progress.Lang.AppError("Nobody asked for " + pcKind, 0).
    END METHOD.

    /* Answers the last open request of this kind */
    METHOD PUBLIC VOID Answer ( INPUT pcKind AS CHARACTER, INPUT pcJson AS LONGCHAR ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        i = Take(pcKind, FALSE).
        oHandlers[i]:HandleReply(NEW Reply(oRequests[i], ParseJson(pcJson))).
    END METHOD.

    /* Answers the first open request of this kind */
    METHOD PUBLIC VOID AnswerFirst ( INPUT pcKind AS CHARACTER, INPUT pcJson AS LONGCHAR ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        i = Take(pcKind, TRUE).
        oHandlers[i]:HandleReply(NEW Reply(oRequests[i], ParseJson(pcJson))).
    END METHOD.

    METHOD PUBLIC VOID RefuseWith ( INPUT pcKind AS CHARACTER, INPUT pcOutcome AS CHARACTER, INPUT piStatus AS INTEGER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        i = Take(pcKind, FALSE).
        oHandlers[i]:HandleReply(NEW Reply(oRequests[i], pcOutcome, piStatus)).
    END METHOD.

    /* The parser only takes UTF, and some tests run without it */
    METHOD PRIVATE JsonObject ParseJson ( INPUT pcJson AS LONGCHAR ):
        DEFINE VARIABLE lcJson AS LONGCHAR NO-UNDO.
        FIX-CODEPAGE(lcJson) = "UTF-8".
        lcJson = REPLACE(pcJson, "'", '"').
        RETURN CAST(NEW ObjectModelParser():Parse(lcJson), JsonObject).
    END METHOD.

    METHOD PRIVATE INTEGER Take ( INPUT pcKind AS CHARACTER, INPUT plFirst AS LOGICAL ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DEFINE VARIABLE k AS INTEGER NO-UNDO.
        DO k = 1 TO iCount:
            i = (IF plFirst THEN k ELSE iCount + 1 - k).
            IF oRequests[i]:Kind EQ pcKind AND NOT lAnswered[i] THEN DO:
                lAnswered[i] = TRUE.
                RETURN i.
            END.
        END.
        UNDO, THROW NEW Progress.Lang.AppError("No open request for " + pcKind, 0).
    END METHOD.

END CLASS.
