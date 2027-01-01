/* Reads the databases that this session is connected to, by the same rules as the web handler, so no server is needed */

USING Progress.Json.ObjectModel.JsonObject.
USING api.ResponseBuilder.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.LocalSource IMPLEMENTS IDataSource:

    DEFINE PRIVATE VARIABLE oBuilder AS ResponseBuilder NO-UNDO.

    CONSTRUCTOR PUBLIC LocalSource():
        oBuilder = NEW ResponseBuilder().
    END CONSTRUCTOR.

    METHOD PUBLIC VOID Send
        ( INPUT poRequest AS Request,
          INPUT poHandler AS IReplyHandler ):

        DEFINE VARIABLE oBody    AS JsonObject NO-UNDO.
        DEFINE VARIABLE lUnknown AS LOGICAL    NO-UNDO.

        lUnknown = LOOKUP(poRequest:Kind, "sessions,indexes,stats,baseline") GT 0 AND NOT CONNECTED(poRequest:DatabaseId).
        IF NOT lUnknown THEN
            oBody = ReadBody(poRequest).

        /* Outside the reading, so that an error in the handler does not look like one of the database */
        poHandler:HandleReply(IF VALID-OBJECT(oBody) THEN NEW Reply(poRequest, oBody) ELSE NEW Reply(poRequest, "local", 0)).

    END METHOD.

    /* Returns ? if the database stops meanwhile. That raises an error or a stop */
    METHOD PRIVATE JsonObject ReadBody ( INPUT poRequest AS Request ):

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.

        DO ON ERROR UNDO, LEAVE ON STOP UNDO, LEAVE:
            CASE poRequest:Kind:
                WHEN "health"    THEN oBody = oBuilder:GetHealth().
                WHEN "databases" THEN oBody = ShortenLabels(oBuilder:GetDatabases()).
                WHEN "sessions"  THEN oBody = oBuilder:GetSessions(poRequest:DatabaseId).
                WHEN "indexes"   THEN oBody = oBuilder:GetIndexes(poRequest:DatabaseId).
                WHEN "stats" OR WHEN "baseline" THEN
                    oBody = (IF poRequest:SessionId EQ ?
                             THEN oBuilder:GetStats(poRequest:DatabaseId, poRequest:Indexes)
                             ELSE oBuilder:GetSessionStats(poRequest:DatabaseId, INTEGER(poRequest:SessionId), poRequest:Indexes)).
            END CASE.
            CATCH oError AS Progress.Lang.Error:
                oBody = ?.
            END CATCH.
        END.

        RETURN oBody.

    END METHOD.

    /* A database that was opened from a folder is named by its whole path */
    METHOD PRIVATE JsonObject ShortenLabels ( INPUT poBody AS JsonObject ):

        DEFINE VARIABLE oDatabase AS JsonObject NO-UNDO.
        DEFINE VARIABLE cLabel    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER    NO-UNDO.

        DO i = 1 TO poBody:GetJsonArray("databases"):Length:
            ASSIGN
                oDatabase = poBody:GetJsonArray("databases"):GetJsonObject(i)
                cLabel    = REPLACE(oDatabase:GetCharacter("label"), "~\", "/").
            oDatabase:Set("label", ENTRY(NUM-ENTRIES(cLabel, "/"), cLabel, "/")).
        END.
        RETURN poBody.

    END METHOD.

END CLASS.
