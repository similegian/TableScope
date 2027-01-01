 /*------------------------------------------------------------------------
    File        : ResponseBuilder
    Purpose     : Builds the answers of the TableScope API from the databases that this session is connected to.
                  Knows nothing about HTTP, so a client can also use it without a server.
    Notes       : The database has to be connected. Callers check that.
  ----------------------------------------------------------------------*/

USING Progress.Json.ObjectModel.JsonObject.
USING Progress.Json.ObjectModel.JsonArray.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS api.ResponseBuilder:

    /* The index arrays of the tables, while an answer is built */
    DEFINE PRIVATE TEMP-TABLE ttIndexes NO-UNDO
        FIELD file_recid AS RECID
        FIELD indexes    AS Progress.Lang.Object
        INDEX idx0 IS PRIMARY UNIQUE
            file_recid.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/health
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetHealth():

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.

        oBody = NEW JsonObject().
        oBody:Add("status",    "ok").
        oBody:Add("version",   "1").
        oBody:Add("timestamp", THIS-OBJECT:FormatUtc(NOW)).

        RETURN oBody.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases
      Notes:   unavailable_db_ids has the databases that have stopped, and is omitted if there are none.
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetDatabases():

        DEFINE VARIABLE oBody      AS JsonObject NO-UNDO.
        DEFINE VARIABLE oDatabases AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oDatabase  AS JsonObject NO-UNDO.
        DEFINE VARIABLE oStopped   AS JsonArray  NO-UNDO.
        DEFINE VARIABLE hDatabases AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hDb        AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery     AS HANDLE     NO-UNDO.

        oDatabases = NEW JsonArray().
        oStopped   = NEW JsonArray().

        hDatabases = data.TableStats:GetAllDatabases().
        hDb        = hDatabases:DEFAULT-BUFFER-HANDLE.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hDb).
        hQuery:QUERY-PREPARE("FOR EACH ttDatabase NO-LOCK").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            IF hDb:BUFFER-FIELD("is_connected"):BUFFER-VALUE THEN DO:
                oDatabase = NEW JsonObject().
                oDatabase:Add("db_id",    hDb:BUFFER-FIELD("db_id"):BUFFER-VALUE).
                oDatabase:Add("label",    hDb:BUFFER-FIELD("db_name"):BUFFER-VALUE).
                oDatabase:Add("type",     hDb:BUFFER-FIELD("db_type"):BUFFER-VALUE).
                oDatabase:Add("platform", "OpenEdge").
                oDatabase:Add("index_activity", TRUE).
                oDatabases:Add(oDatabase).
            END.
            ELSE
                oStopped:Add(STRING(hDb:BUFFER-FIELD("db_id"):BUFFER-VALUE)).
            hQuery:GET-NEXT().
        END.

        oBody = NEW JsonObject().
        oBody:Add("databases", oDatabases).
        IF oStopped:Length GT 0 THEN
            oBody:Add("unavailable_db_ids", oStopped).

        RETURN oBody.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/indexes
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetIndexes
        ( INPUT pcDbId AS CHARACTER ):

        DEFINE VARIABLE oBody   AS JsonObject NO-UNDO.
        DEFINE VARIABLE hTables AS HANDLE     NO-UNDO.

        hTables = data.TableStats:GetDbTables(pcDbId).
        THIS-OBJECT:BuildIndexArrays(data.TableStats:GetDbIndexes(pcDbId), TRUE).

        oBody = NEW JsonObject().
        oBody:Add("tables", THIS-OBJECT:BuildTablesArray(hTables, FALSE, TRUE)).

        RETURN oBody.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/stats - all sessions
      Notes:   plIndexes adds the reads of each index, as for ?indexes=true.
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetStats
        ( INPUT pcDbId AS CHARACTER ):

        RETURN THIS-OBJECT:GetStats(pcDbId, FALSE).

    END METHOD.

    METHOD PUBLIC JsonObject GetStats
        ( INPUT pcDbId    AS CHARACTER,
          INPUT plIndexes AS LOGICAL ):

        RETURN THIS-OBJECT:ReadStats(pcDbId, ?, plIndexes).

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/stats?session_id={n} - per session
      Notes:   piSessionId is the external _Connect-Id value from the API.
               We translate it to _Connect-Usr before calling GetDbSessionStats().
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetSessionStats
        ( INPUT pcDbId      AS CHARACTER,
          INPUT piSessionId AS INTEGER ):

        RETURN THIS-OBJECT:GetSessionStats(pcDbId, piSessionId, FALSE).

    END METHOD.

    METHOD PUBLIC JsonObject GetSessionStats
        ( INPUT pcDbId      AS CHARACTER,
          INPUT piSessionId AS INTEGER,
          INPUT plIndexes   AS LOGICAL ):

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

        oBody = THIS-OBJECT:ReadStats(pcDbId, iConnUsr, plIndexes).

        /* If the session ended meanwhile, the counters may be of the next one with its number. No tables is not an error */
        IF THIS-OBJECT:GetSessionStart(pcDbId, piSessionId) NE dtStarted THEN
            oBody:Set("tables", NEW JsonArray()).
        /* The session that has the number now may not be the one that the client means */
        ELSE IF dtStarted NE ? THEN
            oBody:Add("session_started_at", THIS-OBJECT:FormatUtcExact(dtStarted)).

        RETURN oBody.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: GET /api/databases/{db_id}/sessions
      Notes:   session_id maps to _Connect-Id (external, stable).
               Optional fields (pid, client_type, client_address, started_at) omitted when empty.
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC JsonObject GetSessions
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

        RETURN oBody.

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
               plIndexes - whether to add the reads of the indexes
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE JsonObject ReadStats
        ( INPUT pcDbId    AS CHARACTER,
          INPUT piConnUsr AS INTEGER,
          INPUT plIndexes AS LOGICAL ):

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
            IF plIndexes THEN
                THIS-OBJECT:BuildIndexArrays((IF piConnUsr EQ ?
                                              THEN data.TableStats:GetDbIndexStats(pcDbId)
                                              ELSE data.TableStats:GetDbSessionIndexStats(pcDbId, piConnUsr)), FALSE).
            IF THIS-OBJECT:GetCountingSince(pcDbId) EQ dtSince THEN LEAVE.
            IF i EQ 2 THEN
                UNDO, THROW NEW Progress.Lang.AppError("The statistics were reset during both reads", 0).
        END.

        oBody = NEW JsonObject().
        oBody:Add("timestamp", THIS-OBJECT:FormatUtc(NOW)).
        /* Optional: counting_since - omit if unknown */
        IF dtSince NE ? THEN
            oBody:Add("counting_since", THIS-OBJECT:FormatUtcExact(dtSince)).
        oBody:Add("tables", THIS-OBJECT:BuildTablesArray(hTables, TRUE, plIndexes)).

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
      Input:   plCounters - whether to add the counters of the tables
               plIndexes  - whether to add the indexes, which BuildIndexArrays has prepared
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE JsonArray BuildTablesArray
        ( INPUT hTables    AS HANDLE,
          INPUT plCounters AS LOGICAL,
          INPUT plIndexes  AS LOGICAL ):

        DEFINE VARIABLE oTables AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oTable  AS JsonObject NO-UNDO.
        DEFINE VARIABLE hTable  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE rFile   AS RECID      NO-UNDO.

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
            IF plCounters THEN DO:
                oTable:Add("reads",      hTable:BUFFER-FIELD("reads"):BUFFER-VALUE).
                oTable:Add("creates",    hTable:BUFFER-FIELD("creates"):BUFFER-VALUE).
                oTable:Add("updates",    hTable:BUFFER-FIELD("updates"):BUFFER-VALUE).
                oTable:Add("deletes",    hTable:BUFFER-FIELD("deletes"):BUFFER-VALUE).
                /* Optional: counted - omit if true */
                IF NOT hTable:BUFFER-FIELD("counted"):BUFFER-VALUE THEN
                    oTable:Add("counted", FALSE).
            END.
            IF plIndexes THEN DO:
                rFile = hTable:BUFFER-FIELD("file_recid"):BUFFER-VALUE.
                FIND ttIndexes WHERE ttIndexes.file_recid = rFile NO-ERROR.
                oTable:Add("indexes", (IF AVAILABLE ttIndexes
                                       THEN CAST(ttIndexes.indexes, JsonArray)
                                       ELSE NEW JsonArray())).
            END.
            oTables:Add(oTable).
            hQuery:GET-NEXT().
        END.

        RETURN oTables.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
            EMPTY TEMP-TABLE ttIndexes.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Fills ttIndexes with a JsonArray for each table that has indexes.
      Input:   phIndexes - ttIndex temp-table handle
               plNames   - TRUE for the list of indexes, FALSE for their reads
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE VOID BuildIndexArrays
        ( INPUT phIndexes AS HANDLE,
          INPUT plNames   AS LOGICAL ):

        DEFINE VARIABLE oIndex   AS JsonObject NO-UNDO.
        DEFINE VARIABLE hFile    AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hName    AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hPrimary AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hUnique  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hList    AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hReads   AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hCounted AS HANDLE     NO-UNDO.
        DEFINE VARIABLE oFields AS JsonArray  NO-UNDO.
        DEFINE VARIABLE hIndex  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE hQuery  AS HANDLE     NO-UNDO.
        DEFINE VARIABLE cFields AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE rFile   AS RECID      NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER    NO-UNDO.

        EMPTY TEMP-TABLE ttIndexes.
        hIndex = phIndexes:DEFAULT-BUFFER-HANDLE.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hIndex).
        hQuery:QUERY-PREPARE("FOR EACH ttIndex NO-LOCK").
        hQuery:QUERY-OPEN().

        /* Looking them up by name for each index takes a while with thousands of them */
        ASSIGN
            hFile    = hIndex:BUFFER-FIELD("file_recid")
            hName    = hIndex:BUFFER-FIELD("index_name")
            hPrimary = hIndex:BUFFER-FIELD("is_primary")
            hUnique  = hIndex:BUFFER-FIELD("is_unique")
            hList    = hIndex:BUFFER-FIELD("field_list")
            hReads   = hIndex:BUFFER-FIELD("reads")
            hCounted = hIndex:BUFFER-FIELD("counted").

        DO WHILE hQuery:GET-NEXT():
            oIndex = NEW JsonObject().
            oIndex:Add("index_name", hName:BUFFER-VALUE).
            IF plNames THEN DO:
                /* Optional: primary, unique and fields - omit if false or none */
                IF hPrimary:BUFFER-VALUE THEN
                    oIndex:Add("primary", TRUE).
                IF hUnique:BUFFER-VALUE THEN
                    oIndex:Add("unique", TRUE).
                cFields = hList:BUFFER-VALUE.
                IF cFields NE "" THEN DO:
                    oFields = NEW JsonArray().
                    DO i = 1 TO NUM-ENTRIES(cFields, CHR(1)):
                        oFields:Add(ENTRY(i, cFields, CHR(1))).
                    END.
                    oIndex:Add("fields", oFields).
                END.
            END.
            ELSE DO:
                oIndex:Add("reads", hReads:BUFFER-VALUE).
                IF NOT hCounted:BUFFER-VALUE THEN
                    oIndex:Add("counted", FALSE).
            END.

            rFile = hFile:BUFFER-VALUE.
            FIND ttIndexes WHERE ttIndexes.file_recid = rFile NO-ERROR.
            IF NOT AVAILABLE ttIndexes THEN DO:
                CREATE ttIndexes.
                ASSIGN
                    ttIndexes.file_recid = rFile
                    ttIndexes.indexes    = NEW JsonArray().
            END.
            CAST(ttIndexes.indexes, JsonArray):Add(oIndex).
        END.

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

END CLASS.
