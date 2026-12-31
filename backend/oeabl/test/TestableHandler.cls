/* Keeps the response instead of sending it, because there is no web server */

USING OpenEdge.Net.HTTP.StatusCodeEnum.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestableHandler INHERITS TableScopeHandler:

    DEFINE PUBLIC PROPERTY Body AS JsonObject NO-UNDO
        GET.
        PRIVATE SET.

    /* What happens while the handler reads the counters */
    DEFINE PUBLIC PROPERTY Resets AS INTEGER NO-UNDO
        GET.
        SET ( INPUT piResets AS INTEGER ):
            CAST(THIS-OBJECT:Responses, TestableResponseBuilder):Resets = piResets.
        END SET.
    DEFINE PUBLIC PROPERTY SessionEnds AS LOGICAL NO-UNDO
        GET.
        SET ( INPUT plEnds AS LOGICAL ):
            CAST(THIS-OBJECT:Responses, TestableResponseBuilder):SessionEnds = plEnds.
        END SET.

    CONSTRUCTOR PUBLIC TestableHandler():
        THIS-OBJECT:Responses = NEW TestableResponseBuilder().
    END CONSTRUCTOR.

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

    METHOD OVERRIDE PROTECTED INTEGER WriteJsonResponse
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):
        THIS-OBJECT:Body = oBody.
        RETURN INTEGER(eStatus).
    END METHOD.

END CLASS.
