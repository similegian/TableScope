USING data.TableStats.
USING OpenEdge.Core.Assert.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TableStatsTest:

    DEFINE PRIVATE VARIABLE iMyUsr AS INTEGER NO-UNDO.

    @Before.
    METHOD PUBLIC VOID FindMyConnection():
        FIND FIRST _MyConnection NO-LOCK.
        iMyUsr = _MyConnection._MyConn-UserId.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID CountsEachKindOfActivity():

        DEFINE VARIABLE iAll     AS INT64 EXTENT 4 NO-UNDO.
        DEFINE VARIABLE iSession AS INT64 EXTENT 4 NO-UNDO.

        ASSIGN
            iAll     = Counters(TableStats:GetDbStats("testdb"), "customer")
            iSession = Counters(TableStats:GetDbSessionStats("testdb", iMyUsr), "customer").

        ChangeCustomers().

        AssertGrowth(iAll,     Counters(TableStats:GetDbStats("testdb"), "customer")).
        AssertGrowth(iSession, Counters(TableStats:GetDbSessionStats("testdb", iMyUsr), "customer")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsSessionsApart():

        DEFINE VARIABLE iAll     AS INT64 EXTENT 4 NO-UNDO.
        DEFINE VARIABLE iSession AS INT64 EXTENT 4 NO-UNDO.
        DEFINE VARIABLE iNow     AS INT64 EXTENT 4 NO-UNDO.

        ASSIGN
            iAll     = Counters(TableStats:GetDbStats("testdb"), "customer")
            iSession = Counters(TableStats:GetDbSessionStats("testdb", iMyUsr), "customer").

        OS-COMMAND SILENT VALUE(SUBSTITUTE('"&1/bin/_progres" -b -db "&2" -p "&3"',
            OS-GETENV("DLC"), PDBNAME("testdb"), SEARCH("other-session.p"))).

        iNow = Counters(TableStats:GetDbStats("testdb"), "customer").
        Assert:Equals(iAll[2] + 1, iNow[2]).

        iNow = Counters(TableStats:GetDbSessionStats("testdb", iMyUsr), "customer").
        Assert:Equals(iSession[2], iNow[2]).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID MarksOnlyTablesOutsideTheRangeAsNotCounted():

        Assert:IsTrue (IsCounted(TableStats:GetDbStats("testdb"), "customer")).
        Assert:IsTrue (IsCounted(TableStats:GetDbStats("testdb"), "idle")).
        Assert:IsFalse(IsCounted(TableStats:GetDbStats("testdb"), "outside")).

        Assert:IsTrue (IsCounted(TableStats:GetDbSessionStats("testdb", iMyUsr), "idle")).
        Assert:IsFalse(IsCounted(TableStats:GetDbSessionStats("testdb", iMyUsr), "outside")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID KnowsWhenCountingStarted():

        DEFINE VARIABLE dtBefore AS DATETIME-TZ    NO-UNDO.
        DEFINE VARIABLE iNow     AS INT64 EXTENT 4 NO-UNDO.

        dtBefore = TableStats:GetCountingSince("testdb").
        Assert:IsTrue(dtBefore LE NOW).

        ChangeCustomers().
        OS-COMMAND SILENT VALUE(SUBSTITUTE('"&1/bin/_proutil" "&2" -C zerostats', OS-GETENV("DLC"), PDBNAME("testdb"))).

        Assert:IsTrue(TableStats:GetCountingSince("testdb") GT dtBefore).
        iNow = Counters(TableStats:GetDbStats("testdb"), "customer").
        Assert:Equals(INT64(0), iNow[2]).

    END METHOD.

    METHOD PRIVATE VOID ChangeCustomers():

        DEFINE VARIABLE i AS INTEGER NO-UNDO.

        DO i = 1 TO 3 TRANSACTION:
            CREATE customer.
            customer.name = SUBSTITUTE("test &1", i).
            RELEASE customer.
        END.
        DO i = 1 TO 2 TRANSACTION:
            FIND customer EXCLUSIVE-LOCK WHERE customer.name = SUBSTITUTE("test &1", i).
            customer.name = SUBSTITUTE("changed &1", i).
            RELEASE customer.
        END.
        DO TRANSACTION:
            FIND customer EXCLUSIVE-LOCK WHERE customer.name = "changed 1".
            DELETE customer.
        END.

    END METHOD.

    METHOD PRIVATE VOID AssertGrowth
        ( INPUT piBefore AS INT64 EXTENT 4,
          INPUT piAfter  AS INT64 EXTENT 4 ):

        /* Finding the records again adds reads, and how many is up to the database */
        Assert:IsTrue(piAfter[1] - piBefore[1] GE 3).
        Assert:Equals(piBefore[2] + 3, piAfter[2]).
        Assert:Equals(piBefore[3] + 2, piAfter[3]).
        Assert:Equals(piBefore[4] + 1, piAfter[4]).

    END METHOD.

    METHOD PRIVATE INT64 EXTENT 4 Counters
        ( INPUT phTables AS HANDLE,
          INPUT pcTable  AS CHARACTER ):

        DEFINE VARIABLE hTable AS HANDLE           NO-UNDO.
        DEFINE VARIABLE iValue AS INT64   EXTENT 4 NO-UNDO.

        hTable = FindTable(phTables, pcTable).
        ASSIGN
            iValue[1] = hTable::reads
            iValue[2] = hTable::creates
            iValue[3] = hTable::updates
            iValue[4] = hTable::deletes.
        RETURN iValue.

    END METHOD.

    METHOD PRIVATE LOGICAL IsCounted
        ( INPUT phTables AS HANDLE,
          INPUT pcTable  AS CHARACTER ):
        RETURN FindTable(phTables, pcTable)::counted.
    END METHOD.

    METHOD PRIVATE HANDLE FindTable
        ( INPUT phTables AS HANDLE,
          INPUT pcTable  AS CHARACTER ):
        phTables:DEFAULT-BUFFER-HANDLE:FIND-FIRST("WHERE table_name = " + QUOTER(pcTable)).
        RETURN phTables:DEFAULT-BUFFER-HANDLE.
    END METHOD.

END CLASS.
