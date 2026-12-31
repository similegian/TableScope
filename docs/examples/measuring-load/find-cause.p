/* Lists the indexes of the statistics, and times one lookup for several user numbers. -param has the result file */

DEFINE VARIABLE iPosition AS INTEGER NO-UNDO.
DEFINE VARIABLE iUser     AS INTEGER NO-UNDO.
DEFINE VARIABLE iRuns     AS INTEGER NO-UNDO.

OUTPUT TO VALUE(SESSION:PARAMETER) APPEND.

FOR EACH _File NO-LOCK WHERE _File._File-Name EQ "_TableStat" OR _File._File-Name EQ "_UserTableStat",
    EACH _Index OF _File NO-LOCK,
    EACH _Index-Field OF _Index NO-LOCK,
    FIRST _Field OF _Index-Field NO-LOCK:
    PUT UNFORMATTED SUBSTITUTE("&1 has an index on &2", _File._File-Name, _Field._Field-Name) SKIP.
END.

DO iPosition = 1 TO 3:
    ASSIGN
        iUser = INTEGER(ENTRY(iPosition, "1,10,50"))
        iRuns = 0.
    ETIME(YES).
    DO WHILE ETIME LT 1000:
        FIND FIRST _UserTableStat NO-LOCK
            WHERE _UserTableStat._UserTableStat-Conn EQ iUser
              AND _UserTableStat._UserTableStat-Num  EQ 10 NO-ERROR.
        iRuns = iRuns + 1.
    END.
    PUT UNFORMATTED SUBSTITUTE("One lookup for user number &1: &2 ms", iUser, TRIM(STRING(ETIME / iRuns, ">>>9.99"))) SKIP.
END.

QUIT.
