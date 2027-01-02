/* The counters of the tables and their indexes, and the baselines that they are compared with */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Activity:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}
    {tablescope/ttIndex.i &access="PRIVATE" &name="ttIndex"}

    DEFINE PRIVATE TEMP-TABLE ttCurrent NO-UNDO
        FIELD table_name AS CHARACTER CASE-SENSITIVE
        FIELD counter    AS INT64 EXTENT 4
        FIELD counted    AS LOGICAL
        INDEX idx0 IS PRIMARY UNIQUE table_name.
    DEFINE PRIVATE TEMP-TABLE ttNew         NO-UNDO LIKE ttCurrent.
    DEFINE PRIVATE TEMP-TABLE ttReset       NO-UNDO LIKE ttCurrent.
    DEFINE PRIVATE TEMP-TABLE ttLastRefresh NO-UNDO LIKE ttCurrent.

    DEFINE PRIVATE TEMP-TABLE ttIndexCurrent NO-UNDO
        FIELD table_name AS CHARACTER CASE-SENSITIVE
        FIELD index_name AS CHARACTER CASE-SENSITIVE
        FIELD reads      AS INT64
        FIELD counted    AS LOGICAL
        INDEX idx0 IS PRIMARY UNIQUE table_name index_name.
    DEFINE PRIVATE TEMP-TABLE ttIndexNew  NO-UNDO LIKE ttIndexCurrent.
    DEFINE PRIVATE TEMP-TABLE ttIndexReset NO-UNDO LIKE ttIndexCurrent.
    DEFINE PRIVATE TEMP-TABLE ttIndexLast NO-UNDO LIKE ttIndexCurrent.

    /* Which of these have the counters of the indexes. Without them, their activity is unknown and not zero */
    DEFINE PRIVATE VARIABLE lIndexes      AS LOGICAL NO-UNDO.
    DEFINE PRIVATE VARIABLE lLastIndexes  AS LOGICAL NO-UNDO.
    DEFINE PRIVATE VARIABLE lReset        AS LOGICAL NO-UNDO.
    DEFINE PRIVATE VARIABLE lResetIndexes AS LOGICAL NO-UNDO.

    /* As in the API contract */
    DEFINE PRIVATE TEMP-TABLE ttReceived NO-UNDO SERIALIZE-NAME "tables"
        FIELD table_name AS CHARACTER CASE-SENSITIVE INITIAL ?
        FIELD reads      AS DECIMAL INITIAL ?
        FIELD creates    AS DECIMAL INITIAL ?
        FIELD updates    AS DECIMAL INITIAL ?
        FIELD deletes    AS DECIMAL INITIAL ?
        FIELD counted    AS LOGICAL INITIAL ?.
    DEFINE PRIVATE TEMP-TABLE ttReceivedIndex NO-UNDO SERIALIZE-NAME "indexes"
        FIELD parent_id  AS RECID SERIALIZE-HIDDEN
        FIELD index_name AS CHARACTER CASE-SENSITIVE INITIAL ?
        FIELD reads      AS DECIMAL INITIAL ?
        FIELD counted    AS LOGICAL INITIAL ?
        INDEX idx0 parent_id.
    /* Reads the indexes of each table too. A temp-table alone refuses them */
    DEFINE PRIVATE DATASET dsReceived FOR ttReceived, ttReceivedIndex
        PARENT-ID-RELATION FOR ttReceived, ttReceivedIndex PARENT-ID-FIELD parent_id.

    DEFINE PRIVATE VARIABLE cCountingSince AS CHARACTER NO-UNDO INITIAL ?.
    /* The tables that were parsed last have the indexes that were asked for. A server leaves them out of all tables, if it may
       not read them just then */
    DEFINE PRIVATE VARIABLE lParsedIndexes AS LOGICAL NO-UNDO.

    /* When the server read the counters. Blank until the first ones are there */
    DEFINE PUBLIC PROPERTY LastUpdated AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* Set if the database started counting again while its activity was shown, until the next reset */
    DEFINE PUBLIC PROPERTY RestartedAt AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* The last reset was made without the counters of the indexes, so they have to be read for it */
    DEFINE PUBLIC PROPERTY NeedsIndexBaseline AS LOGICAL NO-UNDO
        GET():
            RETURN lReset AND NOT lResetIndexes.
        END GET.

    /* Takes a response with statistics. Throws an error and changes nothing if a value is missing or wrong, because showing it
       as zero would look like a table without activity. plIndexes tells whether the indexes were asked for */
    METHOD PUBLIC VOID SetCounters ( INPUT poResponse AS JsonObject, INPUT plIndexes AS LOGICAL ):

        DEFINE VARIABLE cSince     AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cTimestamp AS CHARACTER NO-UNDO.

        cTimestamp = JsonReader:GetText(poResponse, "timestamp").
        IF cTimestamp EQ ? OR cTimestamp EQ "" THEN
            UNDO, THROW NEW Progress.Lang.AppError("Invalid timestamp", 0).
        ParseTables(JsonReader:GetArray(poResponse, "tables"), plIndexes).

        TEMP-TABLE ttLastRefresh:COPY-TEMP-TABLE(TEMP-TABLE ttCurrent:HANDLE).
        TEMP-TABLE ttIndexLast:COPY-TEMP-TABLE(TEMP-TABLE ttIndexCurrent:HANDLE).
        /* Before the first data there is nothing to compare with but zero, as for the tables */
        lLastIndexes = lIndexes OR THIS-OBJECT:LastUpdated EQ "".

        /* Compared with counters from before a restart, new activity would look like none */
        cSince = JsonReader:GetText(poResponse, "counting_since").
        IF cSince NE ? THEN DO:
            IF cCountingSince NE ? AND cSince NE cCountingSince THEN DO:
                EMPTY TEMP-TABLE ttReset.
                EMPTY TEMP-TABLE ttLastRefresh.
                EMPTY TEMP-TABLE ttIndexReset.
                EMPTY TEMP-TABLE ttIndexLast.
                /* From zero, which is known */
                ASSIGN
                    lReset                  = FALSE
                    lLastIndexes            = TRUE
                    THIS-OBJECT:RestartedAt = cSince.
            END.
            cCountingSince = cSince.
        END.

        TEMP-TABLE ttCurrent:COPY-TEMP-TABLE(TEMP-TABLE ttNew:HANDLE).
        TEMP-TABLE ttIndexCurrent:COPY-TEMP-TABLE(TEMP-TABLE ttIndexNew:HANDLE).
        ASSIGN
            lIndexes                = lParsedIndexes
            THIS-OBJECT:LastUpdated = cTimestamp.

    END METHOD.

    METHOD PUBLIC VOID ResetBaseline():
        TEMP-TABLE ttReset:COPY-TEMP-TABLE(TEMP-TABLE ttCurrent:HANDLE).
        TEMP-TABLE ttIndexReset:COPY-TEMP-TABLE(TEMP-TABLE ttIndexCurrent:HANDLE).
        ASSIGN
            /* Before the first data, there is nothing to count from but zero */
            lReset                  = THIS-OBJECT:LastUpdated NE ""
            lResetIndexes           = lIndexes
            THIS-OBJECT:RestartedAt = "".
    END METHOD.

    /* A reading for a reset that did not have the counters of the indexes. Tables and indexes both count from it, so that their
       numbers fit. Returns false and ignores one from after a restart, which counts from zero, one without indexes, and one
       without tables, as for an ended session */
    METHOD PUBLIC LOGICAL SetBaseline ( INPUT poResponse AS JsonObject ):
        DEFINE VARIABLE cSince AS CHARACTER NO-UNDO.
        IF NOT THIS-OBJECT:NeedsIndexBaseline THEN RETURN FALSE.
        cSince = JsonReader:GetText(poResponse, "counting_since").
        IF cSince NE ? AND cCountingSince NE ? AND cSince NE cCountingSince THEN RETURN FALSE.
        ParseTables(JsonReader:GetArray(poResponse, "tables"), TRUE).
        IF NOT lParsedIndexes OR NOT CAN-FIND(FIRST ttNew) AND CAN-FIND(FIRST ttCurrent) THEN RETURN FALSE.
        TEMP-TABLE ttReset:COPY-TEMP-TABLE(TEMP-TABLE ttNew:HANDLE).
        TEMP-TABLE ttIndexReset:COPY-TEMP-TABLE(TEMP-TABLE ttIndexNew:HANDLE).
        lResetIndexes = TRUE.
        RETURN TRUE.
    END METHOD.

    /* The indexes are no longer asked for, so what there is gets old. The baseline of the last reset stays */
    METHOD PUBLIC VOID DropIndexes():
        EMPTY TEMP-TABLE ttIndexCurrent.
        EMPTY TEMP-TABLE ttIndexLast.
        ASSIGN
            lIndexes     = FALSE
            lLastIndexes = FALSE.
    END METHOD.

    /* For another server, database or session */
    METHOD PUBLIC VOID Clear():
        EMPTY TEMP-TABLE ttCurrent.
        EMPTY TEMP-TABLE ttReset.
        EMPTY TEMP-TABLE ttLastRefresh.
        DropIndexes().
        EMPTY TEMP-TABLE ttIndexReset.
        ASSIGN
            lReset                  = FALSE
            lResetIndexes           = FALSE
            cCountingSince          = ?
            THIS-OBJECT:LastUpdated = ""
            THIS-OBJECT:RestartedAt = "".
    END METHOD.

    /* The activity of every table since the baseline of the window. A counter that went down counts as no activity */
    METHOD PUBLIC VOID GetRows ( INPUT pcWindow AS CHARACTER, INPUT plIndexes AS LOGICAL, OUTPUT TABLE FOR ttRow ):

        DEFINE VARIABLE iBase     AS INT64   NO-UNDO EXTENT 4.
        DEFINE VARIABLE i         AS INTEGER NO-UNDO.

        EMPTY TEMP-TABLE ttRow.
        FOR EACH ttCurrent:
            iBase = 0.
            CASE pcWindow:
                WHEN "since_reset" THEN DO:
                    FIND ttReset WHERE ttReset.table_name EQ ttCurrent.table_name NO-ERROR.
                    IF AVAILABLE ttReset THEN iBase = ttReset.counter.
                END.
                WHEN "since_last_refresh" THEN DO:
                    FIND ttLastRefresh WHERE ttLastRefresh.table_name EQ ttCurrent.table_name NO-ERROR.
                    IF AVAILABLE ttLastRefresh THEN iBase = ttLastRefresh.counter.
                END.
            END CASE.

            CREATE ttRow.
            ASSIGN
                ttRow.table_name = ttCurrent.table_name
                ttRow.sort_name  = ttCurrent.table_name
                ttRow.counted    = ttCurrent.counted.
            DO i = 1 TO 4:
                ttRow.metric_value[i] = MAXIMUM(0, ttCurrent.counter[i] - iBase[i]).
                ttRow.metric_value[5] = ttRow.metric_value[5] + ttRow.metric_value[i].
            END.
        END.

        IF NOT plIndexes OR NOT HasIndexBaseline(pcWindow) THEN RETURN.
        FOR EACH ttIndexCurrent WHERE ttIndexCurrent.reads GT 0:
            IF ttIndexCurrent.reads GT GetIndexBase(ttIndexCurrent.table_name, ttIndexCurrent.index_name, pcWindow) THEN DO:
                FIND ttRow WHERE ttRow.table_name EQ ttIndexCurrent.table_name NO-ERROR.
                IF AVAILABLE ttRow THEN ttRow.index_active = TRUE.
            END.
        END.

    END METHOD.

    /* The reads of the indexes of one table since the baseline of the window. Only the names, reads and counted are set.
       reads is ? if there is nothing to compare with, and without the current counters there are no rows */
    METHOD PUBLIC VOID GetIndexReads ( INPUT pcTable AS CHARACTER, INPUT pcWindow AS CHARACTER, OUTPUT TABLE FOR ttIndex ):

        DEFINE VARIABLE lKnown AS LOGICAL NO-UNDO.

        EMPTY TEMP-TABLE ttIndex.
        lKnown = HasIndexBaseline(pcWindow).
        FOR EACH ttIndexCurrent WHERE ttIndexCurrent.table_name EQ pcTable:
            CREATE ttIndex.
            ASSIGN
                ttIndex.index_name = ttIndexCurrent.index_name
                ttIndex.counted    = ttIndexCurrent.counted.
            IF lKnown THEN
                ttIndex.reads = MAXIMUM(0, ttIndexCurrent.reads - GetIndexBase(pcTable, ttIndexCurrent.index_name, pcWindow)).
        END.

    END METHOD.

    METHOD PRIVATE LOGICAL HasIndexBaseline ( INPUT pcWindow AS CHARACTER ):
        CASE pcWindow:
            WHEN "since_reset"        THEN RETURN NOT lReset OR lResetIndexes.
            WHEN "since_last_refresh" THEN RETURN lLastIndexes.
            OTHERWISE                      RETURN TRUE.
        END CASE.
    END METHOD.

    METHOD PRIVATE INT64 GetIndexBase ( INPUT pcTable AS CHARACTER, INPUT pcIndex AS CHARACTER, INPUT pcWindow AS CHARACTER ):
        CASE pcWindow:
            WHEN "since_reset" THEN DO:
                FIND ttIndexReset WHERE ttIndexReset.table_name EQ pcTable AND ttIndexReset.index_name EQ pcIndex NO-ERROR.
                IF AVAILABLE ttIndexReset THEN RETURN ttIndexReset.reads.
            END.
            WHEN "since_last_refresh" THEN DO:
                FIND ttIndexLast WHERE ttIndexLast.table_name EQ pcTable AND ttIndexLast.index_name EQ pcIndex NO-ERROR.
                IF AVAILABLE ttIndexLast THEN RETURN ttIndexLast.reads.
            END.
        END CASE.
        RETURN INT64(0).
    END METHOD.

    /* READ-JSON is much faster than reading value by value. A value that is missing stays unknown */
    METHOD PRIVATE VOID ParseTables ( INPUT poTables AS JsonArray, INPUT plIndexes AS LOGICAL ):

        DEFINE VARIABLE oWrapped AS JsonObject NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER    NO-UNDO.

        IF NOT VALID-OBJECT(poTables) THEN
            UNDO, THROW NEW Progress.Lang.AppError("Invalid list of tables", 0).

        EMPTY TEMP-TABLE ttNew.
        EMPTY TEMP-TABLE ttIndexNew.
        DATASET dsReceived:EMPTY-DATASET().
        lParsedIndexes = plIndexes.
        IF poTables:Length EQ 0 THEN RETURN.
        /* Without the other values of the response, which may be anything */
        oWrapped = NEW JsonObject().
        oWrapped:Add("tables", CAST(poTables:Clone(), JsonArray)).
        IF NOT DATASET dsReceived:READ-JSON("JsonObject", oWrapped, "EMPTY") THEN
            UNDO, THROW NEW Progress.Lang.AppError("Invalid tables", 0).
        IF plIndexes THEN DO:
            lParsedIndexes = FALSE.
            DO i = 1 TO poTables:Length WHILE NOT lParsedIndexes:
                lParsedIndexes = poTables:GetJsonObject(i):Has("indexes").
            END.
        END.

        FOR EACH ttReceived:
            /* An unknown number makes the whole condition unknown, and that counts as invalid too */
            IF (ttReceived.table_name NE ? AND ttReceived.table_name NE "" AND ttReceived.reads GE 0 AND ttReceived.creates GE 0
                AND ttReceived.updates GE 0 AND ttReceived.deletes GE 0 AND TRUNCATE(ttReceived.reads, 0) EQ ttReceived.reads
                AND TRUNCATE(ttReceived.creates, 0) EQ ttReceived.creates AND TRUNCATE(ttReceived.updates, 0) EQ ttReceived.updates
                AND TRUNCATE(ttReceived.deletes, 0) EQ ttReceived.deletes) EQ TRUE THEN.
            ELSE
                UNDO, THROW NEW Progress.Lang.AppError("Invalid counters", 0).
            CREATE ttNew.
            ASSIGN
                ttNew.table_name = ttReceived.table_name
                ttNew.counter[1] = ttReceived.reads
                ttNew.counter[2] = ttReceived.creates
                ttNew.counter[3] = ttReceived.updates
                ttNew.counter[4] = ttReceived.deletes
                ttNew.counted    = NOT (ttReceived.counted EQ FALSE).
            IF plIndexes THEN
                FOR EACH ttReceivedIndex WHERE ttReceivedIndex.parent_id EQ RECID(ttReceived):
                    IF (ttReceivedIndex.index_name NE ? AND ttReceivedIndex.index_name NE "" AND ttReceivedIndex.reads GE 0
                        AND TRUNCATE(ttReceivedIndex.reads, 0) EQ ttReceivedIndex.reads) EQ TRUE THEN.
                    ELSE
                        UNDO, THROW NEW Progress.Lang.AppError("Invalid index counters", 0).
                    CREATE ttIndexNew.
                    ASSIGN
                        ttIndexNew.table_name = ttReceived.table_name
                        ttIndexNew.index_name = ttReceivedIndex.index_name
                        ttIndexNew.reads      = ttReceivedIndex.reads
                        ttIndexNew.counted    = NOT (ttReceivedIndex.counted EQ FALSE).
                END.
        END.

    END METHOD.

END CLASS.
