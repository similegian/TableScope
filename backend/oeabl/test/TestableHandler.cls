/* Keeps the response instead of sending it, because there is no web server */

USING OpenEdge.Net.HTTP.StatusCodeEnum.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestableHandler INHERITS TableScopeHandler:

    DEFINE PUBLIC PROPERTY Body AS JsonObject NO-UNDO
        GET.
        PRIVATE SET.

    /* Things that happen while the handler reads the counters */
    /* How often the statistics are reset: once after each time that the handler asks for the last reset */
    DEFINE PUBLIC PROPERTY Resets AS INTEGER NO-UNDO
        GET.
        SET.
    DEFINE PUBLIC PROPERTY SessionEnds AS LOGICAL NO-UNDO
        GET.
        SET.

    METHOD PUBLIC INTEGER Get
        ( INPUT pcUriTemplate AS CHARACTER,
          INPUT pcDbId        AS CHARACTER,
          INPUT pcQuery       AS CHARACTER ):
        RETURN THIS-OBJECT:HandleGet(NEW FakeWebRequest(pcUriTemplate, pcDbId, pcQuery)).
    END METHOD.

    METHOD PUBLIC INTEGER NotAllowed():
        RETURN THIS-OBJECT:HandleNotAllowedMethod(NEW FakeWebRequest("/api/health", "", "")).
    END METHOD.

    METHOD PUBLIC INTEGER Fail ( INPUT poError AS Progress.Lang.Error ):
        RETURN THIS-OBJECT:HandleException(poError, NEW FakeWebRequest("/api/health", "", "")).
    END METHOD.

    METHOD OVERRIDE PROTECTED DATETIME-TZ GetCountingSince ( INPUT pcDbId AS CHARACTER ):
        IF THIS-OBJECT:Resets GT 0 THEN DO:
            THIS-OBJECT:Resets = THIS-OBJECT:Resets - 1.
            RETURN ADD-INTERVAL(SUPER:GetCountingSince(pcDbId), -1 - THIS-OBJECT:Resets, "hours").
        END.
        RETURN SUPER:GetCountingSince(pcDbId).
    END METHOD.

    METHOD OVERRIDE PROTECTED DATETIME-TZ GetSessionStart ( INPUT pcDbId AS CHARACTER, INPUT piSessionId AS INTEGER ):
        RETURN (IF THIS-OBJECT:SessionEnds THEN ? ELSE SUPER:GetSessionStart(pcDbId, piSessionId)).
    END METHOD.

    METHOD OVERRIDE PROTECTED INTEGER WriteJsonResponse
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):
        THIS-OBJECT:Body = oBody.
        RETURN INTEGER(eStatus).
    END METHOD.

END CLASS.
