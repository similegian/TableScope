 /*------------------------------------------------------------------------
    File        : TableScopeHandler
    Purpose     : REST web handler for the TableScope API
    Syntax      :
    Description : Routes /api requests to the appropriate serve method.
                  All data access is delegated to data.TableStats.
    Author(s)   : SiL
    Created     : Sat Mar 14 14:40:23 AEST 2026
    Notes       :
  ----------------------------------------------------------------------*/

USING OpenEdge.Web.WebResponse.
USING OpenEdge.Web.WebResponseWriter.
USING OpenEdge.Net.HTTP.IHttpResponse.
USING OpenEdge.Net.HTTP.StatusCodeEnum.
USING OpenEdge.Web.WebHandler.
USING Progress.Json.ObjectModel.JsonObject.
USING Progress.Json.ObjectModel.JsonArray.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TableScopeHandler INHERITS WebHandler:

    /*------------------------------------------------------------------------------
      Purpose: Handler for unsupported methods - returns 405.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleNotAllowedMethod
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:MethodNotAllowed, "Method not allowed").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Handler for unknown methods - returns 501.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleNotImplemented
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotImplemented, "Not implemented").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Handler for unexpected errors - returns 500.
      Notes:   The base class writes the details to the agent log. The client gets
               only a general message, because the details can reveal internals.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleException
        ( INPUT poError   AS Progress.Lang.Error,
          INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        SUPER:HandleException(poError, poRequest).
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:InternalServerError, "Internal server error").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Main GET handler - routes by UriTemplate.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleGet
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):

        DEFINE VARIABLE cDbId           AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cSessionIdParam AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iSessionId      AS INTEGER   NO-UNDO.

        CASE poRequest:UriTemplate:

            WHEN "/api/health" THEN
                RETURN THIS-OBJECT:ServeHealth().

            WHEN "/api/databases" THEN
                RETURN THIS-OBJECT:ServeDatabases().

            WHEN "/api/databases/~{db_id~}/sessions" THEN DO:
                cDbId = poRequest:GetPathParameter("db_id").
                IF NOT CONNECTED(cDbId) THEN
                    RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Database not found").
                RETURN THIS-OBJECT:ServeSessions(cDbId).
            END.

            WHEN "/api/databases/~{db_id~}/stats" THEN DO:
                cDbId = poRequest:GetPathParameter("db_id").
                IF NOT CONNECTED(cDbId) THEN
                    RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Database not found").

                cSessionIdParam = poRequest:URI:GetQueryValue("session_id").
                IF cSessionIdParam NE ? THEN DO:
                    /* INTEGER() rounds decimals, so only digits are let through */
                    ASSIGN iSessionId = INTEGER(cSessionIdParam) NO-ERROR.
                    IF ERROR-STATUS:ERROR OR iSessionId LE 0 OR TRIM(cSessionIdParam, "0123456789") NE "" THEN
                        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:BadRequest, "Invalid session_id").
                    RETURN THIS-OBJECT:ServeSessionStats(cDbId, iSessionId).
                END.
                ELSE
                    RETURN THIS-OBJECT:ServeDbStats(cDbId).
            END.

            OTHERWISE
                RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Not found").

        END CASE.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/health
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER ServeHealth():

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.

        oBody = NEW JsonObject().
        oBody:Add("status",    "ok").
        oBody:Add("version",   "1").
        oBody:Add("timestamp", THIS-OBJECT:FormatUtc(NOW)).

        RETURN THIS-OBJECT:WriteJsonResponse(oBody, StatusCodeEnum:OK).

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases
      Returns all connected databases discovered via NUM-DBS / LDBNAME().
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER ServeDatabases():

        DEFINE VARIABLE oBody      AS JsonObject NO-UNDO.
        DEFINE VARIABLE oDatabases AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oDatabase  AS JsonObject NO-UNDO.
        DEFINE VARIABLE hDatabases AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hDb        AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery     AS HANDLE     NO-UNDO.

        oDatabases = NEW JsonArray().

        hDatabases = data.TableStats:GetAllDatabases().
        hDb        = hDatabases:DEFAULT-BUFFER-HANDLE.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hDb).
        hQuery:QUERY-PREPARE("FOR EACH ttDatabase NO-LOCK").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            oDatabase = NEW JsonObject().
            oDatabase:Add("db_id",    hDb:BUFFER-FIELD("db_id"):BUFFER-VALUE).
            oDatabase:Add("label",    hDb:BUFFER-FIELD("db_name"):BUFFER-VALUE).
            oDatabase:Add("type",     hDb:BUFFER-FIELD("db_type"):BUFFER-VALUE).
            oDatabase:Add("platform", "OpenEdge").
            oDatabases:Add(oDatabase).
            hQuery:GET-NEXT().
        END.

        oBody = NEW JsonObject().
        oBody:Add("databases", oDatabases).

        RETURN THIS-OBJECT:WriteJsonResponse(oBody, StatusCodeEnum:OK).

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/stats - all sessions
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER ServeDbStats
        ( INPUT pcDbId AS CHARACTER ):

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.

        oBody = THIS-OBJECT:ReadStats(pcDbId, ?).

        RETURN THIS-OBJECT:WriteJsonResponse(oBody, StatusCodeEnum:OK).

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/stats?session_id={n} - per session
      Notes:   piSessionId is the external _Connect-Id value from the API.
               We translate it to _Connect-Usr before calling GetDbSessionStats().
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER ServeSessionStats
        ( INPUT pcDbId     AS CHARACTER,
          INPUT piSessionId AS INTEGER ):

        DEFINE VARIABLE oBody        AS JsonObject  NO-UNDO.
        DEFINE VARIABLE hConnections AS HANDLE      NO-UNDO.
        DEFINE VARIABLE hConn        AS HANDLE      NO-UNDO.
        DEFINE VARIABLE iConnUsr     AS INTEGER     NO-UNDO.
        DEFINE VARIABLE dtStarted    AS DATETIME-TZ NO-UNDO.

        /* Translate external session_id (_Connect-Id) to internal _Connect-Usr. 0 has no statistics */
        hConnections = data.TableStats:GetDbConnections(pcDbId).
        hConn        = hConnections:DEFAULT-BUFFER-HANDLE.
        hConn:FIND-FIRST("WHERE connect_id = " + STRING(piSessionId)) NO-ERROR.
        IF hConn:AVAILABLE AND hConn:BUFFER-FIELD("usr"):BUFFER-VALUE NE ? THEN
            ASSIGN
                iConnUsr  = hConn:BUFFER-FIELD("usr"):BUFFER-VALUE
                dtStarted = hConn:BUFFER-FIELD("connect_since"):BUFFER-VALUE.

        oBody = THIS-OBJECT:ReadStats(pcDbId, iConnUsr).

        /* If the session ended meanwhile, the counters may be of the next one with its number. No tables is not an error */
        IF THIS-OBJECT:GetSessionStart(pcDbId, piSessionId) NE dtStarted THEN
            oBody:Set("tables", NEW JsonArray()).
        /* The session that has the number now may not be the one that the client means */
        ELSE IF dtStarted NE ? THEN
            oBody:Add("session_started_at", THIS-OBJECT:FormatUtcExact(dtStarted)).

        RETURN THIS-OBJECT:WriteJsonResponse(oBody, StatusCodeEnum:OK).

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/sessions
      Notes:   session_id maps to _Connect-Id (external, stable).
               Optional fields (pid, client_type, client_address, started_at) omitted when empty.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER ServeSessions
        ( INPUT pcDbId AS CHARACTER ):

        DEFINE VARIABLE oBody        AS JsonObject NO-UNDO.
        DEFINE VARIABLE oSessions    AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oSession     AS JsonObject NO-UNDO.
        DEFINE VARIABLE hConnections AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hConn        AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery       AS HANDLE     NO-UNDO.
        DEFINE VARIABLE iPid         AS INTEGER    NO-UNDO.
        DEFINE VARIABLE cClientType  AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cAddress     AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE dtSince      AS DATETIME-TZ NO-UNDO.

        oSessions = NEW JsonArray().

        hConnections = data.TableStats:GetDbConnections(pcDbId).
        hConn        = hConnections:DEFAULT-BUFFER-HANDLE.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hConn).
        /* Filter to external connection types only */
        hQuery:QUERY-PREPARE("FOR EACH ttConnection NO-LOCK WHERE LOOKUP(connect_type, 'SELF,REMC,BTCH') GT 0").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:

            oSession = NEW JsonObject().

            /* Required fields */
            oSession:Add("session_id", hConn:BUFFER-FIELD("connect_id"):BUFFER-VALUE).
            oSession:Add("username",   hConn:BUFFER-FIELD("username"):BUFFER-VALUE).

            /* Optional: pid - omit if zero */
            iPid = hConn:BUFFER-FIELD("pid"):BUFFER-VALUE.
            IF iPid GT 0 THEN
                oSession:Add("pid", iPid).

            /* Optional: client_type - omit if empty */
            cClientType = hConn:BUFFER-FIELD("client_type"):BUFFER-VALUE.
            IF cClientType NE "" AND cClientType NE ? THEN
                oSession:Add("client_type", cClientType).

            /* Optional: client_address - omit if unknown, as for clients that use shared memory */
            cAddress = hConn:BUFFER-FIELD("ip_address"):BUFFER-VALUE.
            IF cAddress NE "" AND cAddress NE ? THEN
                oSession:Add("client_address", cAddress).

            /* Optional: started_at - omit if unknown */
            dtSince = hConn:BUFFER-FIELD("connect_since"):BUFFER-VALUE.
            IF dtSince NE ? THEN
                oSession:Add("started_at", THIS-OBJECT:FormatUtcExact(dtSince)).

            oSessions:Add(oSession).
            hQuery:GET-NEXT().

        END.

        oBody = NEW JsonObject().
        oBody:Add("sessions", oSessions).

        RETURN THIS-OBJECT:WriteJsonResponse(oBody, StatusCodeEnum:OK).

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Shared helper - builds the body of a stats response.
      Input:   piConnUsr - internal connection number, or ? for all sessions
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE JsonObject ReadStats
        ( INPUT pcDbId    AS CHARACTER,
          INPUT piConnUsr AS INTEGER ):

        DEFINE VARIABLE oBody   AS JsonObject  NO-UNDO.
        DEFINE VARIABLE hTables AS HANDLE      NO-UNDO.
        DEFINE VARIABLE dtSince AS DATETIME-TZ NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER     NO-UNDO.

        /* If the statistics are reset meanwhile, some counters are from before that, so read them again.
           If that happens twice, an error is better than wrong counters: clients keep what they have */
        DO i = 1 TO 2:
            dtSince = THIS-OBJECT:GetCountingSince(pcDbId).
            hTables = (IF piConnUsr EQ ?
                       THEN data.TableStats:GetDbStats(pcDbId)
                       ELSE data.TableStats:GetDbSessionStats(pcDbId, piConnUsr)).
            IF THIS-OBJECT:GetCountingSince(pcDbId) EQ dtSince THEN LEAVE.
            IF i EQ 2 THEN
                UNDO, THROW NEW Progress.Lang.AppError("The statistics were reset during both reads", 0).
        END.

        oBody = NEW JsonObject().
        oBody:Add("timestamp", THIS-OBJECT:FormatUtc(NOW)).
        /* Optional: counting_since - omit if unknown */
        IF dtSince NE ? THEN
            oBody:Add("counting_since", THIS-OBJECT:FormatUtcExact(dtSince)).
        oBody:Add("tables", THIS-OBJECT:BuildTablesArray(hTables)).

        RETURN oBody.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: These two are methods of their own so that the tests can change what
               they return during a request.
    ------------------------------------------------------------------------------*/
    METHOD PROTECTED DATETIME-TZ GetCountingSince
        ( INPUT pcDbId AS CHARACTER ):
        RETURN data.TableStats:GetCountingSince(pcDbId).
    END METHOD.

    METHOD PROTECTED DATETIME-TZ GetSessionStart
        ( INPUT pcDbId      AS CHARACTER,
          INPUT piSessionId AS INTEGER ):
        RETURN data.TableStats:GetSessionStart(pcDbId, piSessionId).
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Shared helper - builds a JsonArray from a ttTableStats temp-table handle.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE JsonArray BuildTablesArray
        ( INPUT hTables AS HANDLE ):

        DEFINE VARIABLE oTables AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oTable  AS JsonObject NO-UNDO.
        DEFINE VARIABLE hTable  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery  AS HANDLE     NO-UNDO.

        oTables = NEW JsonArray().
        hTable  = hTables:DEFAULT-BUFFER-HANDLE.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hTable).
        hQuery:QUERY-PREPARE("FOR EACH ttTableStats NO-LOCK").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            oTable = NEW JsonObject().
            oTable:Add("table_name", hTable:BUFFER-FIELD("table_name"):BUFFER-VALUE).
            oTable:Add("reads",      hTable:BUFFER-FIELD("reads"):BUFFER-VALUE).
            oTable:Add("creates",    hTable:BUFFER-FIELD("creates"):BUFFER-VALUE).
            oTable:Add("updates",    hTable:BUFFER-FIELD("updates"):BUFFER-VALUE).
            oTable:Add("deletes",    hTable:BUFFER-FIELD("deletes"):BUFFER-VALUE).
            /* Optional: counted - omit if true */
            IF NOT hTable:BUFFER-FIELD("counted"):BUFFER-VALUE THEN
                oTable:Add("counted", FALSE).
            oTables:Add(oTable).
            hQuery:GET-NEXT().
        END.

        RETURN oTables.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Format a moment as the API requires, e.g. 2024-03-01T14:22:00Z.
      Notes:   DATETIME-TZ(value, 0) is the same moment in UTC. ISO-DATE() adds
               milliseconds and an offset, so only the first 19 characters are used.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE CHARACTER FormatUtc
        ( INPUT ptzMoment AS DATETIME-TZ ):

        RETURN SUBSTRING(ISO-DATE(DATETIME-TZ(ptzMoment, 0)), 1, 19) + "Z".

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: The same with milliseconds, e.g. 2024-03-01T14:22:00.123Z.
      Notes:   For the starts that clients compare. Two can be in the same second.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE CHARACTER FormatUtcExact
        ( INPUT ptzMoment AS DATETIME-TZ ):

        RETURN SUBSTRING(ISO-DATE(DATETIME-TZ(ptzMoment, 0)), 1, 23) + "Z".

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Write a JSON body response with the given status code.
    ------------------------------------------------------------------------------*/
    METHOD PROTECTED INTEGER WriteJsonResponse
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):

        DEFINE VARIABLE oResponse AS IHttpResponse     NO-UNDO.
        DEFINE VARIABLE oWriter   AS WebResponseWriter NO-UNDO.
        DEFINE VARIABLE lcBody    AS LONGCHAR          NO-UNDO.

        oResponse = NEW WebResponse().
        oBody:Write(lcBody).

        ASSIGN
            oResponse:StatusCode    = INTEGER(eStatus)
            oResponse:ContentType   = "application/json":U
            oResponse:ContentLength = LENGTH(lcBody, "RAW":U)
            oResponse:Entity        = oBody.

        ASSIGN oWriter = NEW WebResponseWriter(oResponse).
        oWriter:Open().
        oWriter:Write(lcBody).
        oWriter:Close().

        RETURN oResponse:StatusCode.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Write a JSON error response: { "error": "<message>" }
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER WriteErrorResponse
        ( INPUT eStatus  AS StatusCodeEnum,
          INPUT cMessage AS CHARACTER ):

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.
        oBody = NEW JsonObject().
        oBody:Add("error", cMessage).
        RETURN THIS-OBJECT:WriteJsonResponse(oBody, eStatus).

    END METHOD.

END CLASS.
