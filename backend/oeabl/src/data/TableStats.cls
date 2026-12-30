 /*------------------------------------------------------------------------
    File        : TableStats
    Purpose     : Data access layer - VST queries returning temp-table handles.
                  No HTTP or JSON dependencies. Reusable by web, GUI, and ChUI clients.
    Syntax      :
    Description :
    Author(s)   : SiL
    Created     : Sat Mar 14 22:46:20 AEST 2026
    Notes       :
  ----------------------------------------------------------------------*/

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS data.TableStats:

    DEFINE STATIC TEMP-TABLE ttDatabase NO-UNDO
        FIELD db_id     AS CHARACTER
        FIELD db_name   AS CHARACTER
        FIELD db_type   AS CHARACTER
        INDEX idx0 IS PRIMARY UNIQUE
            db_id.

    DEFINE STATIC TEMP-TABLE ttConnection NO-UNDO
        FIELD connect_id    AS INT64
        FIELD usr           AS INTEGER
        FIELD username      AS CHARACTER
        FIELD pid           AS INTEGER
        FIELD connect_type  AS CHARACTER
        FIELD client_type   AS CHARACTER
        FIELD ip_address    AS CHARACTER
        FIELD connect_since AS DATETIME-TZ
        INDEX idx0 IS PRIMARY UNIQUE
            connect_id.

    DEFINE STATIC TEMP-TABLE ttTableStats NO-UNDO
        FIELD table_name    AS CHARACTER
        FIELD reads         AS INT64
        FIELD creates       AS INT64
        FIELD updates       AS INT64
        FIELD deletes       AS INT64
        FIELD counted       AS LOGICAL INITIAL FALSE
        INDEX idx0 IS PRIMARY UNIQUE
            table_name.

    /*------------------------------------------------------------------------------
      Purpose: Returns all connected databases via NUM-DBS / LDBNAME().
      Returns: ttDatabase temp-table handle.
      Notes:   NUM-DBS still counts a database that has been stopped, so each one is checked.
    ------------------------------------------------------------------------------*/
    METHOD STATIC PUBLIC HANDLE GetAllDatabases():

        DEFINE VARIABLE iDbIndex AS INTEGER NO-UNDO.

        EMPTY TEMP-TABLE ttDatabase.

        DO iDbIndex = 1 TO NUM-DBS:
            IF NOT CONNECTED(LDBNAME(iDbIndex)) THEN NEXT.
            CREATE ttDatabase.
            ASSIGN
                ttDatabase.db_id   = LDBNAME(iDbIndex)
                ttDatabase.db_name = PDBNAME(iDbIndex)
                ttDatabase.db_type = DBTYPE(iDbIndex).
        END.

        RETURN TEMP-TABLE ttDatabase:HANDLE.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Returns when the statistics of a database last started at zero.
      Notes:   That is its start, or a later PROUTIL -C zerostats.
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC STATIC DATETIME-TZ GetCountingSince
        ( INPUT pcDbLogicalName AS CHARACTER ):

        DEFINE VARIABLE hStatusBuffer AS HANDLE NO-UNDO.

        CREATE BUFFER hStatusBuffer FOR TABLE SUBSTITUTE("&1._DbStatus", pcDbLogicalName).
        hStatusBuffer:FIND-FIRST("", NO-LOCK).
        RETURN hStatusBuffer:BUFFER-FIELD("_DbStatus-ZeroStatsDate-TZ"):BUFFER-VALUE.

        FINALLY:
            IF VALID-HANDLE(hStatusBuffer) THEN DELETE OBJECT hStatusBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Returns all active connections for a database.
      Returns: ttConnection temp-table handle.
      Notes:   connect_id = _Connect-Id  (external, used as session_id in the API)
               usr        = _Connect-Usr (internal, used for per-session VST queries)
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC STATIC HANDLE GetDbConnections
        ( INPUT pcDbLogicalName AS CHARACTER ):

        DEFINE VARIABLE hConnectBuffer AS HANDLE NO-UNDO.
        DEFINE VARIABLE hQuery         AS HANDLE NO-UNDO.

        EMPTY TEMP-TABLE ttConnection.

        CREATE BUFFER hConnectBuffer FOR TABLE SUBSTITUTE("&1._Connect", pcDbLogicalName).

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hConnectBuffer).
        hQuery:QUERY-PREPARE("FOR EACH _Connect NO-LOCK").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            CREATE ttConnection.
            ASSIGN
                ttConnection.connect_id    = hConnectBuffer:BUFFER-FIELD("_Connect-Id"):BUFFER-VALUE
                ttConnection.usr           = hConnectBuffer:BUFFER-FIELD("_Connect-Usr"):BUFFER-VALUE
                ttConnection.username      = hConnectBuffer:BUFFER-FIELD("_Connect-Name"):BUFFER-VALUE
                ttConnection.pid           = hConnectBuffer:BUFFER-FIELD("_Connect-Pid"):BUFFER-VALUE
                ttConnection.connect_type  = hConnectBuffer:BUFFER-FIELD("_Connect-Type"):BUFFER-VALUE
                ttConnection.client_type   = hConnectBuffer:BUFFER-FIELD("_Connect-ClientType"):BUFFER-VALUE
                ttConnection.ip_address    = hConnectBuffer:BUFFER-FIELD("_Connect-IPAddress"):BUFFER-VALUE
                ttConnection.connect_since = hConnectBuffer:BUFFER-FIELD("_Connect-Time-TZ"):BUFFER-VALUE.
            hQuery:GET-NEXT().
        END.

        RETURN TEMP-TABLE ttConnection:HANDLE.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
            IF VALID-HANDLE(hConnectBuffer) THEN
                DELETE OBJECT hConnectBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Returns when a session connected, or ? if there is none.
      Input:   piConnectId - external connection number (_Connect-Id)
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC STATIC DATETIME-TZ GetSessionStart
        ( INPUT pcDbLogicalName AS CHARACTER,
          INPUT piConnectId     AS INTEGER ):

        DEFINE VARIABLE hConnectBuffer AS HANDLE      NO-UNDO.
        DEFINE VARIABLE dtSince        AS DATETIME-TZ NO-UNDO.

        CREATE BUFFER hConnectBuffer FOR TABLE SUBSTITUTE("&1._Connect", pcDbLogicalName).
        hConnectBuffer:FIND-FIRST("WHERE _Connect-Id = " + STRING(piConnectId), NO-LOCK) NO-ERROR.
        dtSince = (IF hConnectBuffer:AVAILABLE THEN hConnectBuffer:BUFFER-FIELD("_Connect-Time-TZ"):BUFFER-VALUE ELSE ?).
        RETURN dtSince.

        FINALLY:
            IF VALID-HANDLE(hConnectBuffer) THEN DELETE OBJECT hConnectBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Returns per-session table stats for a given database and connection.
      Input:   pcDbLogicalName - logical database name (LDBNAME value)
               piConnUsr       - internal connection number (_Connect-Usr), NOT _Connect-Id
      Returns: ttTableStats temp-table handle. A table without a statistics record is outside the range
               that the database counts (-tablerangesize), so counted is FALSE for it.
    ------------------------------------------------------------------------------*/
    METHOD STATIC PUBLIC HANDLE GetDbSessionStats
        ( INPUT pcDbLogicalName AS CHARACTER,
          INPUT piConnUsr       AS INTEGER ):

        DEFINE VARIABLE hFileBuffer AS HANDLE    NO-UNDO.
        DEFINE VARIABLE hStatBuffer AS HANDLE    NO-UNDO.
        DEFINE VARIABLE hQuery      AS HANDLE    NO-UNDO.
        DEFINE VARIABLE cQuery      AS CHARACTER NO-UNDO.

        EMPTY TEMP-TABLE ttTableStats.

        IF piConnUsr GT 0 THEN DO:
            CREATE BUFFER hFileBuffer FOR TABLE SUBSTITUTE("&1._File",          pcDbLogicalName).
            CREATE BUFFER hStatBuffer FOR TABLE SUBSTITUTE("&1._UserTableStat", pcDbLogicalName).
    
            CREATE QUERY hQuery.
            hQuery:SET-BUFFERS(hFileBuffer, hStatBuffer).
    
            cQuery = "FOR EACH _File NO-LOCK"
                   + " WHERE _File._File-Number > 0"
                   + "   AND _File._Tbl-Type = 'T',"
                   + " FIRST _UserTableStat OUTER-JOIN NO-LOCK"
                   + " WHERE _UserTableStat._UserTableStat-Num  = _File._File-Number"
                   + "   AND _UserTableStat._UserTableStat-Conn = " + STRING(piConnUsr).
    
            hQuery:QUERY-PREPARE(cQuery).
            hQuery:QUERY-OPEN().
            hQuery:GET-FIRST().
    
            DO WHILE NOT hQuery:QUERY-OFF-END:
                CREATE ttTableStats.
                ASSIGN ttTableStats.table_name = hFileBuffer:BUFFER-FIELD("_File-Name"):BUFFER-VALUE.
                IF hStatBuffer:AVAILABLE THEN
                    ASSIGN
                        ttTableStats.counted = TRUE
                        ttTableStats.reads   = hStatBuffer:BUFFER-FIELD("_UserTableStat-Read"):BUFFER-VALUE
                        ttTableStats.creates = hStatBuffer:BUFFER-FIELD("_UserTableStat-Create"):BUFFER-VALUE
                        ttTableStats.updates = hStatBuffer:BUFFER-FIELD("_UserTableStat-Update"):BUFFER-VALUE
                        ttTableStats.deletes = hStatBuffer:BUFFER-FIELD("_UserTableStat-Delete"):BUFFER-VALUE.
                hQuery:GET-NEXT().
            END.
        END.

        RETURN TEMP-TABLE ttTableStats:HANDLE.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
            IF VALID-HANDLE(hStatBuffer) THEN DELETE OBJECT hStatBuffer NO-ERROR.
            IF VALID-HANDLE(hFileBuffer) THEN DELETE OBJECT hFileBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Returns all-sessions table stats for a given database.
      Input:   pcDbLogicalName - logical database name (LDBNAME value)
      Returns: ttTableStats temp-table handle. A table without a statistics record is outside the range
               that the database counts (-tablerangesize), so counted is FALSE for it.
    ------------------------------------------------------------------------------*/
    METHOD PUBLIC STATIC HANDLE GetDbStats
        ( INPUT pcDbLogicalName AS CHARACTER ):

        DEFINE VARIABLE hFileBuffer AS HANDLE    NO-UNDO.
        DEFINE VARIABLE hStatBuffer AS HANDLE    NO-UNDO.
        DEFINE VARIABLE hQuery      AS HANDLE    NO-UNDO.
        DEFINE VARIABLE cQuery      AS CHARACTER NO-UNDO.

        EMPTY TEMP-TABLE ttTableStats.

        CREATE BUFFER hFileBuffer FOR TABLE SUBSTITUTE("&1._File",      pcDbLogicalName).
        CREATE BUFFER hStatBuffer FOR TABLE SUBSTITUTE("&1._TableStat", pcDbLogicalName).

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hFileBuffer, hStatBuffer).

        cQuery = "FOR EACH _File NO-LOCK"
               + " WHERE _File._File-Number > 0"
               + "   AND _File._Tbl-Type = 'T',"
               + " FIRST _TableStat OUTER-JOIN NO-LOCK"
               + " WHERE _TableStat._TableStat-Id = _File._File-Number".

        hQuery:QUERY-PREPARE(cQuery).
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            CREATE ttTableStats.
            ASSIGN ttTableStats.table_name = hFileBuffer:BUFFER-FIELD("_File-Name"):BUFFER-VALUE.
            IF hStatBuffer:AVAILABLE THEN
                ASSIGN
                    ttTableStats.counted = TRUE
                    ttTableStats.reads   = hStatBuffer:BUFFER-FIELD("_TableStat-Read"):BUFFER-VALUE
                    ttTableStats.creates = hStatBuffer:BUFFER-FIELD("_TableStat-Create"):BUFFER-VALUE
                    ttTableStats.updates = hStatBuffer:BUFFER-FIELD("_TableStat-Update"):BUFFER-VALUE
                    ttTableStats.deletes = hStatBuffer:BUFFER-FIELD("_TableStat-Delete"):BUFFER-VALUE.
            hQuery:GET-NEXT().
        END.

        RETURN TEMP-TABLE ttTableStats:HANDLE.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
            IF VALID-HANDLE(hStatBuffer) THEN DELETE OBJECT hStatBuffer NO-ERROR.
            IF VALID-HANDLE(hFileBuffer) THEN DELETE OBJECT hFileBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

END CLASS.
