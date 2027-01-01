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

    /* The build resets the statistics and then restarts the database, before the tests. Must stay the first test that needs that */
    @Test.
    METHOD PUBLIC VOID CountsFromTheRestartAfterAReset():
        FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Type = "BROK".
        Assert:IsTrue(TableStats:GetCountingSince("testdb") GE _Connect._Connect-Time-TZ).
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
    METHOD PUBLIC VOID MarksOnlyTablesOutsideTheRangeAsNotCounted():

        Assert:IsTrue (IsCounted(TableStats:GetDbStats("testdb"), "customer")).
        Assert:IsTrue (IsCounted(TableStats:GetDbStats("testdb"), "idle")).
        Assert:IsFalse(IsCounted(TableStats:GetDbStats("testdb"), "outside")).

        /* Sessions have a range of their own, which is smaller here */
        Assert:IsTrue (IsCounted(TableStats:GetDbSessionStats("testdb", iMyUsr), "customer")).
        Assert:IsFalse(IsCounted(TableStats:GetDbSessionStats("testdb", iMyUsr), "idle")).
        Assert:IsFalse(IsCounted(TableStats:GetDbSessionStats("testdb", iMyUsr), "outside")).

    END METHOD.

    /* The same names as the Java backend gives them, because pins and thresholds are saved by name */
    @Test.
    METHOD PUBLIC VOID AddsTheOwnerOnlyToTablesWithTheSameName():
        AssertNames(TableStats:GetDbStats("testdb")).
        AssertNames(TableStats:GetDbSessionStats("testdb", iMyUsr)).
    END METHOD.

    /* The counters are found by record number, so this checks the calculation with a search that does not need it */
    @Test.
    METHOD PUBLIC VOID ReadsTheRecordsOfTheRightSession():

        DEFINE VARIABLE iUsr  AS INTEGER          NO-UNDO.
        DEFINE VARIABLE iRead AS INT64   EXTENT 4 NO-UNDO.
        DEFINE VARIABLE iMine AS INTEGER          NO-UNDO.

        ChangeCustomers().
        FIND _File NO-LOCK WHERE _File._File-Name = "customer" AND _File._Owner = "PUB".

        DO iUsr = 1 TO iMyUsr + 1:
            iRead = Counters(TableStats:GetDbSessionStats("testdb", iUsr), "customer").
            FIND FIRST _UserTableStat NO-LOCK
                WHERE _UserTableStat._UserTableStat-Conn = iUsr
                  AND _UserTableStat._UserTableStat-Num  = _File._File-Number.
            Assert:Equals(_UserTableStat._UserTableStat-Create, iRead[2]).
            Assert:Equals(_UserTableStat._UserTableStat-Update, iRead[3]).
            Assert:Equals(_UserTableStat._UserTableStat-Delete, iRead[4]).
            IF iUsr EQ iMyUsr THEN iMine = iRead[2].
        END.
        Assert:IsTrue(iMine GE 3).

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

    METHOD PRIVATE VOID AssertNames ( INPUT phTables AS HANDLE ):

        DEFINE VARIABLE hQuery AS HANDLE    NO-UNDO.
        DEFINE VARIABLE cNames AS CHARACTER NO-UNDO.

        CREATE QUERY hQuery.
        hQuery:SET-BUFFERS(phTables:DEFAULT-BUFFER-HANDLE).
        hQuery:QUERY-PREPARE("FOR EACH ttTableStats BY table_name").
        hQuery:QUERY-OPEN().
        DO WHILE hQuery:GET-NEXT():
            cNames = cNames + " " + phTables:DEFAULT-BUFFER-HANDLE::table_name.
        END.
        Assert:Equals(' "SALES.CUSTOMER" ARCHIVE.INVOICE customer idle outside SALES.CUSTOMER SALES.INVOICE', cNames).

        Assert:IsTrue (IsCounted(phTables, "customer")).
        Assert:IsFalse(IsCounted(phTables, "SALES.CUSTOMER")).

        FINALLY:
            DELETE OBJECT hQuery NO-ERROR.
        END FINALLY.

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
