/* The rows to show: filtered, marked, sorted and split into pages. Pinned tables come first and are never filtered out */

USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.TableView:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}
    {tablescope/ttRow.i &access="PRIVATE" &name="ttPage"}

    DEFINE PUBLIC PROPERTY SearchTerm     AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* table_name or one of TableMarks:Metrics */
    DEFINE PUBLIC PROPERTY SortColumn     AS CHARACTER NO-UNDO INITIAL "total" GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY SortDescending AS LOGICAL   NO-UNDO INITIAL TRUE    GET. PRIVATE SET.

    /* All tables of the database */
    DEFINE PUBLIC PROPERTY TableCount      AS INTEGER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY NotCountedCount AS INTEGER NO-UNDO GET. PRIVATE SET.
    /* The filtered ones, on all pages */
    DEFINE PUBLIC PROPERTY RowCount        AS INTEGER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY WarningCount    AS INTEGER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY CriticalCount   AS INTEGER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Totals          AS INT64   NO-UNDO EXTENT 5 GET. PRIVATE SET.

    /* The first page is 1. There is always one, even without rows */
    DEFINE PUBLIC PROPERTY PageNumber AS INTEGER NO-UNDO INITIAL 1 GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY PageCount  AS INTEGER NO-UNDO INITIAL 1 GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY FirstRow   AS INTEGER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY LastRow    AS INTEGER NO-UNDO GET. PRIVATE SET.

    /* Goes up with every update */
    DEFINE PUBLIC PROPERTY Version AS INTEGER NO-UNDO GET. PRIVATE SET.

    /* Update has to be called after these */

    METHOD PUBLIC VOID SetSearchTerm ( INPUT pcTerm AS CHARACTER ):
        ASSIGN
            THIS-OBJECT:SearchTerm = TRIM(pcTerm)
            THIS-OBJECT:PageNumber = 1.
    END METHOD.

    /* A second choice of the same column turns the order around */
    METHOD PUBLIC VOID ChooseSortColumn ( INPUT pcColumn AS CHARACTER ):
        ASSIGN
            THIS-OBJECT:SortDescending = (IF pcColumn EQ THIS-OBJECT:SortColumn
                                          THEN NOT THIS-OBJECT:SortDescending
                                          ELSE pcColumn NE "table_name")
            THIS-OBJECT:SortColumn     = pcColumn.
    END METHOD.

    METHOD PUBLIC VOID GoToPage ( INPUT piPage AS INTEGER ):
        THIS-OBJECT:PageNumber = MAXIMUM(1, piPage).
    END METHOD.

    METHOD PUBLIC VOID Update
        ( INPUT poActivity    AS Activity,
          INPUT poMarks       AS TableMarks,
          INPUT poPreferences AS Preferences,
          INPUT plIndexes     AS LOGICAL ):

        DEFINE VARIABLE lHideInactive AS LOGICAL   NO-UNDO.
        DEFINE VARIABLE cSearch       AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iTotals       AS INT64     NO-UNDO EXTENT 5.
        DEFINE VARIABLE iTables       AS INTEGER   NO-UNDO.
        DEFINE VARIABLE iRows         AS INTEGER   NO-UNDO.
        DEFINE VARIABLE i             AS INTEGER   NO-UNDO.

        poActivity:GetRows(poPreferences:ComparisonWindow, plIndexes, OUTPUT TABLE ttRow BY-REFERENCE).
        poMarks:MarkRows(INPUT-OUTPUT TABLE ttRow BY-REFERENCE).
        ASSIGN
            lHideInactive               = poPreferences:HideInactive
            cSearch                     = THIS-OBJECT:SearchTerm
            THIS-OBJECT:NotCountedCount = 0
            THIS-OBJECT:WarningCount    = 0
            THIS-OBJECT:CriticalCount   = 0.

        FOR EACH ttRow:
            iTables = iTables + 1.
            IF NOT ttRow.counted THEN THIS-OBJECT:NotCountedCount = THIS-OBJECT:NotCountedCount + 1.

            IF NOT ttRow.pinned
                AND ((lHideInactive AND ttRow.metric_value[5] EQ 0 AND NOT ttRow.index_active)
                     OR (cSearch NE "" AND INDEX(ttRow.sort_name, cSearch) EQ 0)) THEN DO:
                DELETE ttRow.
                NEXT.
            END.

            DO i = 1 TO 5:
                iTotals[i] = iTotals[i] + ttRow.metric_value[i].
            END.
            iRows = iRows + 1.
            IF ttRow.row_severity EQ "warning"  THEN THIS-OBJECT:WarningCount  = THIS-OBJECT:WarningCount + 1.
            IF ttRow.row_severity EQ "critical" THEN THIS-OBJECT:CriticalCount = THIS-OBJECT:CriticalCount + 1.
        END.

        ASSIGN
            THIS-OBJECT:TableCount = iTables
            THIS-OBJECT:RowCount   = iRows
            THIS-OBJECT:Totals     = iTotals.
        SortRows().

        ASSIGN
            THIS-OBJECT:Version    = THIS-OBJECT:Version + 1
            THIS-OBJECT:PageCount  = MAXIMUM(1, INTEGER(TRUNCATE((THIS-OBJECT:RowCount + poPreferences:PageSize - 1) / poPreferences:PageSize, 0)))
            THIS-OBJECT:PageNumber = MINIMUM(THIS-OBJECT:PageNumber, THIS-OBJECT:PageCount)
            THIS-OBJECT:LastRow    = MINIMUM(THIS-OBJECT:RowCount, THIS-OBJECT:PageNumber * poPreferences:PageSize)
            THIS-OBJECT:FirstRow   = (IF THIS-OBJECT:RowCount EQ 0 THEN 0 ELSE (THIS-OBJECT:PageNumber - 1) * poPreferences:PageSize + 1).

    END METHOD.

    /* The rows of the current page, by position */
    METHOD PUBLIC VOID GetPage ( OUTPUT TABLE FOR ttPage ):
        EMPTY TEMP-TABLE ttPage.
        FOR EACH ttRow WHERE ttRow.position GE THIS-OBJECT:FirstRow AND ttRow.position LE THIS-OBJECT:LastRow:
            CREATE ttPage.
            BUFFER-COPY ttRow TO ttPage.
        END.
    END METHOD.

    /* The rows of all pages, by position */
    METHOD PUBLIC VOID GetAllRows ( OUTPUT TABLE FOR ttRow ):
    END METHOD.

    METHOD PRIVATE VOID SortRows():

        DEFINE VARIABLE hQuery    AS HANDLE    NO-UNDO.
        DEFINE VARIABLE cField    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iPosition AS INTEGER   NO-UNDO.

        cField = (IF THIS-OBJECT:SortColumn EQ "table_name"
                  THEN "ttRow.sort_name"
                  ELSE SUBSTITUTE("ttRow.metric_value[&1]", LOOKUP(THIS-OBJECT:SortColumn, TableMarks:Metrics))).

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(BUFFER ttRow:HANDLE).
        /* PRESELECT, because the loop changes an indexed field */
        hQuery:QUERY-PREPARE(SUBSTITUTE("PRESELECT EACH ttRow BY ttRow.pinned DESCENDING BY &1 &2 BY ttRow.sort_name",
            cField, STRING(THIS-OBJECT:SortDescending, "DESCENDING/"))).
        hQuery:QUERY-OPEN().
        hQuery:GET-FIRST().
        DO WHILE NOT hQuery:QUERY-OFF-END:
            ASSIGN
                iPosition      = iPosition + 1
                ttRow.position = iPosition.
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
