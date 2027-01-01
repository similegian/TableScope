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
        FIELD db_id        AS CHARACTER
        FIELD db_name      AS CHARACTER
        FIELD db_type      AS CHARACTER
        FIELD is_connected AS LOGICAL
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
        FIELD table_num     AS INTEGER
        FIELD table_name    AS CHARACTER
        FIELD file_name     AS CHARACTER
        FIELD file_owner    AS CHARACTER
        FIELD reads         AS INT64
        FIELD creates       AS INT64
        FIELD updates       AS INT64
        FIELD deletes       AS INT64
        FIELD counted       AS LOGICAL INITIAL FALSE
        INDEX idx0 IS PRIMARY UNIQUE
            table_name
        INDEX idx1 IS UNIQUE
            table_num
        INDEX idx2
            file_name.

    /*------------------------------------------------------------------------------
      Purpose: Returns all databases of this session via NUM-DBS / LDBNAME().
      Returns: ttDatabase temp-table handle.
      Notes:   NUM-DBS still counts a database that has been stopped, and LDBNAME still has its name. It is not
               connected then.
    ------------------------------------------------------------------------------*/
    METHOD STATIC PUBLIC HANDLE GetAllDatabases():

        DEFINE VARIABLE iDbIndex AS INTEGER NO-UNDO.

        EMPTY TEMP-TABLE ttDatabase.

        DO iDbIndex = 1 TO NUM-DBS:
            CREATE ttDatabase.
            ASSIGN
                ttDatabase.db_id        = LDBNAME(iDbIndex)
                ttDatabase.db_name      = PDBNAME(iDbIndex)
                ttDatabase.db_type      = DBTYPE(iDbIndex)
                ttDatabase.is_connected = CONNECTED(LDBNAME(iDbIndex)).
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
      Notes:   _UserTableStat has an index only on its record number. Any other condition reads the records
               of all sessions before this one, which takes seconds. Each session has a block of records of
               the same size, in the order of _Connect-Usr from 0, so session 1 starts after one block.
    ------------------------------------------------------------------------------*/
    METHOD STATIC PUBLIC HANDLE GetDbSessionStats
        ( INPUT pcDbLogicalName AS CHARACTER,
          INPUT piConnUsr       AS INTEGER ):

        DEFINE VARIABLE hStatBuffer AS HANDLE NO-UNDO.
        DEFINE VARIABLE iBlockSize  AS INT64  NO-UNDO.

        EMPTY TEMP-TABLE ttTableStats.

        IF piConnUsr GT 0 THEN DO:
            LoadTables(pcDbLogicalName).

            CREATE BUFFER hStatBuffer FOR TABLE SUBSTITUTE("&1._UserTableStat", pcDbLogicalName).
            hStatBuffer:FIND-FIRST("WHERE _UserTableStat-Conn = 1", NO-LOCK) NO-ERROR.
            IF hStatBuffer:AVAILABLE THEN DO:
                iBlockSize = hStatBuffer:BUFFER-FIELD("_UserTableStat-Id"):BUFFER-VALUE - 1.
                LoadCounters(hStatBuffer, "_UserTableStat-Num", "_UserTableStat",
                    SUBSTITUTE("WHERE _UserTableStat-Id > &1 AND _UserTableStat-Id <= &2 AND _UserTableStat-Conn = &3",
                        piConnUsr * iBlockSize, (piConnUsr + 1) * iBlockSize, piConnUsr)).
            END.
        END.

        RETURN TEMP-TABLE ttTableStats:HANDLE.

        FINALLY:
            IF VALID-HANDLE(hStatBuffer) THEN DELETE OBJECT hStatBuffer NO-ERROR.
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

        DEFINE VARIABLE hStatBuffer AS HANDLE NO-UNDO.

        EMPTY TEMP-TABLE ttTableStats.
        LoadTables(pcDbLogicalName).

        CREATE BUFFER hStatBuffer FOR TABLE SUBSTITUTE("&1._TableStat", pcDbLogicalName).
        LoadCounters(hStatBuffer, "_TableStat-Id", "_TableStat", "").

        RETURN TEMP-TABLE ttTableStats:HANDLE.

        FINALLY:
            IF VALID-HANDLE(hStatBuffer) THEN DELETE OBJECT hStatBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Adds every table to ttTableStats, as not counted.
      Notes:   Tables made with SQL can have the same name if their owners differ. Only then, all but the one of
               PUB keep the owner in front. SQL also allows dots in names, so those are quoted. The Java backend
               does the same, so that saved pins and thresholds fit both.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE STATIC VOID LoadTables
        ( INPUT pcDbLogicalName AS CHARACTER ):

        DEFINE VARIABLE hFileBuffer AS HANDLE NO-UNDO.
        DEFINE VARIABLE hQuery      AS HANDLE NO-UNDO.

        DEFINE BUFFER bOther FOR ttTableStats.

        CREATE BUFFER hFileBuffer FOR TABLE SUBSTITUTE("&1._File", pcDbLogicalName).
        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(hFileBuffer).
        hQuery:QUERY-PREPARE("FOR EACH _File NO-LOCK WHERE _File._File-Number > 0 AND _File._Tbl-Type = 'T'").
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            CREATE ttTableStats.
            ASSIGN
                ttTableStats.table_num  = hFileBuffer:BUFFER-FIELD("_File-Number"):BUFFER-VALUE
                ttTableStats.file_name  = hFileBuffer:BUFFER-FIELD("_File-Name"):BUFFER-VALUE
                ttTableStats.file_owner = hFileBuffer:BUFFER-FIELD("_Owner"):BUFFER-VALUE
                ttTableStats.table_name = Quoted(ttTableStats.file_owner) + "." + Quoted(ttTableStats.file_name).
            hQuery:GET-NEXT().
        END.

        /* In the order of the numbers, because this changes the names */
        FOR EACH ttTableStats USE-INDEX idx1:
            IF ttTableStats.file_owner EQ "PUB"
                OR NOT CAN-FIND(FIRST bOther WHERE bOther.file_name EQ ttTableStats.file_name
                                               AND bOther.table_num NE ttTableStats.table_num) THEN
                ttTableStats.table_name = Quoted(ttTableStats.file_name).
        END.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
            IF VALID-HANDLE(hFileBuffer) THEN DELETE OBJECT hFileBuffer NO-ERROR.
        END FINALLY.

    END METHOD.

    /* Only if needed to tell a dot in a name from the one after the owner */
    METHOD PRIVATE STATIC CHARACTER Quoted ( INPUT pcName AS CHARACTER ):
        RETURN (IF INDEX(pcName, ".") GT 0 OR INDEX(pcName, '"') GT 0 THEN '"' + REPLACE(pcName, '"', '""') + '"' ELSE pcName).
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Adds the counters to the tables in ttTableStats.
      Input:   phStatBuffer - buffer of _TableStat or _UserTableStat
               pcNumField   - its field with the table number
               pcPrefix     - what the names of its counters start with
               pcWhere      - which records to read
      Notes:   One query for all counters. A join with _File asks the database once for each table.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE STATIC VOID LoadCounters
        ( INPUT phStatBuffer AS HANDLE,
          INPUT pcNumField   AS CHARACTER,
          INPUT pcPrefix     AS CHARACTER,
          INPUT pcWhere      AS CHARACTER ):

        DEFINE VARIABLE hQuery    AS HANDLE  NO-UNDO.
        DEFINE VARIABLE iTableNum AS INTEGER NO-UNDO.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(phStatBuffer).
        hQuery:QUERY-PREPARE(SUBSTITUTE("FOR EACH &1 NO-LOCK &2", phStatBuffer:NAME, pcWhere)).
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().

        DO WHILE NOT hQuery:QUERY-OFF-END:
            iTableNum = phStatBuffer:BUFFER-FIELD(pcNumField):BUFFER-VALUE.
            FIND ttTableStats WHERE ttTableStats.table_num = iTableNum NO-ERROR.
            IF AVAILABLE ttTableStats AND NOT ttTableStats.counted THEN
                ASSIGN
                    ttTableStats.counted = TRUE
                    ttTableStats.reads   = phStatBuffer:BUFFER-FIELD(pcPrefix + "-Read"):BUFFER-VALUE
                    ttTableStats.creates = phStatBuffer:BUFFER-FIELD(pcPrefix + "-Create"):BUFFER-VALUE
                    ttTableStats.updates = phStatBuffer:BUFFER-FIELD(pcPrefix + "-Update"):BUFFER-VALUE
                    ttTableStats.deletes = phStatBuffer:BUFFER-FIELD(pcPrefix + "-Delete"):BUFFER-VALUE.
            hQuery:GET-NEXT().
        END.

        FINALLY:
            IF VALID-HANDLE(hQuery) THEN DO:
                hQuery:QUERY-CLOSE().
                DELETE OBJECT hQuery NO-ERROR.
            END.
        END FINALLY.

    END METHOD.

END CLASS.
