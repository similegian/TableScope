/* Times TableStats.cls alone, without PASOE and HTTP.
   -param "<folder with data/TableStats.cls>,<user number>,<result file>" */

BLOCK-LEVEL ON ERROR UNDO, THROW.

DEFINE VARIABLE cResult AS CHARACTER NO-UNDO.
DEFINE VARIABLE cWhat   AS CHARACTER NO-UNDO.
DEFINE VARIABLE hTables AS HANDLE    NO-UNDO.
DEFINE VARIABLE iUser   AS INTEGER   NO-UNDO.
DEFINE VARIABLE iWhat   AS INTEGER   NO-UNDO.
DEFINE VARIABLE iRuns   AS INTEGER   NO-UNDO.
DEFINE VARIABLE iTotal  AS INTEGER   NO-UNDO.

ASSIGN
    PROPATH = ENTRY(1, SESSION:PARAMETER) + "," + PROPATH
    iUser   = INTEGER(ENTRY(2, SESSION:PARAMETER))
    cResult = ENTRY(3, SESSION:PARAMETER).

DO iWhat = 1 TO 2:
    /* Repeats for two seconds, because a single fast run is too short to time */
    iRuns = 0.
    ETIME(YES).
    DO WHILE iRuns EQ 0 OR ETIME LT 2000:
        /* Dynamic, because PROPATH is set only when this program runs */
        IF iWhat EQ 1 THEN
            ASSIGN
                cWhat   = "All sessions"
                hTables = DYNAMIC-INVOKE("data.TableStats", "GetDbStats", LDBNAME(1)).
        ELSE
            ASSIGN
                cWhat   = SUBSTITUTE("User number &1", iUser)
                hTables = DYNAMIC-INVOKE("data.TableStats", "GetDbSessionStats", LDBNAME(1), iUser).
        iRuns = iRuns + 1.
    END.
    iTotal = ETIME.

    OUTPUT TO VALUE(cResult) APPEND.
    PUT UNFORMATTED SUBSTITUTE("&1, &2: &3 ms on average, &4 runs",
        LDBNAME(1), cWhat, TRIM(STRING(iTotal / iRuns, ">>>>>>9.9")), iRuns) SKIP.
    OUTPUT CLOSE.
END.

QUIT.
