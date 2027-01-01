/* Keeps the response instead of sending it, because there is no web server */

USING OpenEdge.Core.Assert.
USING OpenEdge.Net.HTTP.StatusCodeEnum.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestableHandler INHERITS TableScopeHandler:

    DEFINE PUBLIC PROPERTY Body AS JsonObject NO-UNDO
        GET.
        PRIVATE SET.

    DEFINE PRIVATE VARIABLE iStatus AS INTEGER NO-UNDO.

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
        RETURN SentStatus(THIS-OBJECT:HandleGet(NEW FakeWebRequest(pcUriTemplate, pcDbId, pcQuery))).
    END METHOD.

    METHOD PUBLIC INTEGER NotAllowed():
        RETURN SentStatus(THIS-OBJECT:HandleNotAllowedMethod(NEW FakeWebRequest("/api/health", "", ""))).
    END METHOD.

    METHOD PUBLIC INTEGER Fail ( INPUT poError AS Progress.Lang.Error ):
        RETURN SentStatus(THIS-OBJECT:HandleException(poError, NEW FakeWebRequest("/api/health", "", ""))).
    END METHOD.

    /* The handler has to return 0, or PASOE tries to send a second response */
    METHOD PRIVATE INTEGER SentStatus ( INPUT piReturned AS INTEGER ):
        Assert:Equals(0, piReturned).
        RETURN iStatus.
    END METHOD.

    METHOD OVERRIDE PROTECTED VOID SendJson
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):
        ASSIGN
            THIS-OBJECT:Body = oBody
            iStatus          = INTEGER(eStatus).
    END METHOD.

END CLASS.
