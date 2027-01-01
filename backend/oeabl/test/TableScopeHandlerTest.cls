USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TableScopeHandlerTest:

    DEFINE PRIVATE VARIABLE oHandler   AS TestableHandler NO-UNDO.
    DEFINE PRIVATE VARIABLE iMySession AS INTEGER         NO-UNDO.

    @Before.
    METHOD PUBLIC VOID SetUp():
        oHandler = NEW TestableHandler().
        FIND FIRST _MyConnection NO-LOCK.
        FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Usr = _MyConnection._MyConn-UserId.
        iMySession = _Connect._Connect-Id.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID Health():
        Assert:Equals(200, oHandler:Get("/api/health", "", "")).
        Assert:Equals("ok", oHandler:Body:GetCharacter("status")).
        Assert:Equals("1",  oHandler:Body:GetCharacter("version")).
        AssertUtc(oHandler:Body:GetCharacter("timestamp")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID Databases():

        DEFINE VARIABLE oDatabase AS JsonObject NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases", "", "")).
        Assert:Equals(1, oHandler:Body:GetJsonArray("databases"):Length).
        Assert:IsFalse(oHandler:Body:Has("unavailable_db_ids")).

        oDatabase = oHandler:Body:GetJsonArray("databases"):GetJsonObject(1).
        Assert:Equals("testdb",   oDatabase:GetCharacter("db_id")).
        Assert:Equals("OpenEdge", oDatabase:GetCharacter("platform")).
        Assert:Equals("PROGRESS", oDatabase:GetCharacter("type")).
        Assert:IsTrue(oDatabase:GetCharacter("label") GT "").
        Assert:IsTrue(oDatabase:GetLogical("index_activity")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID Stats():

        DEFINE VARIABLE oTable AS JsonObject NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "")).
        AssertUtc(oHandler:Body:GetCharacter("timestamp")).
        AssertUtcExact(oHandler:Body:GetCharacter("counting_since")).
        Assert:IsFalse(oHandler:Body:Has("session_started_at")).
        Assert:Equals(7, oHandler:Body:GetJsonArray("tables"):Length).

        oTable = FindTable("customer").
        Assert:IsTrue(oTable:GetInt64("reads")   GE 0).
        Assert:IsTrue(oTable:GetInt64("creates") GE 0).
        Assert:IsTrue(oTable:GetInt64("updates") GE 0).
        Assert:IsTrue(oTable:GetInt64("deletes") GE 0).
        Assert:IsFalse(oTable:Has("counted")).

        oTable = FindTable("outside").
        Assert:IsFalse(oTable:GetLogical("counted")).
        Assert:Equals(INT64(0), oTable:GetInt64("reads")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID Indexes():

        DEFINE VARIABLE oTable  AS JsonObject NO-UNDO.
        DEFINE VARIABLE oIndex  AS JsonObject NO-UNDO.
        DEFINE VARIABLE oFields AS JsonArray  NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/indexes", "testdb", "")).
        Assert:Equals(7, oHandler:Body:GetJsonArray("tables"):Length).

        oTable = FindTable("customer").
        Assert:IsFalse(oTable:Has("reads")).
        Assert:Equals(2, oTable:GetJsonArray("indexes"):Length).

        oIndex = FindIndex("customer", "name").
        Assert:IsTrue(oIndex:GetLogical("primary")).
        Assert:IsFalse(oIndex:Has("unique")).
        Assert:IsFalse(oIndex:Has("reads")).

        oIndex = FindIndex("customer", "nr_name").
        Assert:IsFalse(oIndex:Has("primary")).
        oFields = oIndex:GetJsonArray("fields").
        Assert:Equals("nr,name", oFields:GetCharacter(1) + "," + oFields:GetCharacter(2)).

        Assert:IsTrue(FindIndex("idle", "key"):GetLogical("unique")).
        Assert:IsFalse(FindIndex('"SALES.CUSTOMER"', "default"):Has("fields")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID StatsWithIndexes():

        DEFINE VARIABLE oIndex AS JsonObject NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "?indexes=true")).
        oIndex = FindIndex("customer", "name").
        Assert:IsTrue(oIndex:GetInt64("reads") GE 0).
        Assert:IsFalse(oIndex:Has("counted")).
        Assert:IsFalse(oIndex:Has("primary")).
        Assert:IsTrue(FindTable("customer"):Has("reads")).
        oIndex = FindIndex("outside", "name").
        Assert:IsFalse(oIndex:GetLogical("counted")).
        Assert:Equals(INT64(0), oIndex:GetInt64("reads")).

        /* Of one session, which counts fewer of them here */
        Assert:Equals(200, GetSessionStats(STRING(iMySession) + "&indexes=true")).
        Assert:IsTrue(oHandler:Body:Has("session_started_at")).
        Assert:IsFalse(FindIndex("customer", "name"):Has("counted")).
        Assert:IsFalse(FindIndex("customer", "nr_name"):GetLogical("counted")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID StatsWithoutIndexes():
        oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "").
        Assert:IsFalse(FindTable("customer"):Has("indexes")).
        oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "?indexes=false").
        Assert:IsFalse(FindTable("customer"):Has("indexes")).
        GetSessionStats(STRING(iMySession)).
        Assert:IsFalse(FindTable("customer"):Has("indexes")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID Sessions():

        DEFINE VARIABLE oSession AS JsonObject NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/sessions", "testdb", "")).

        oSession = FindSession(iMySession).
        Assert:IsTrue(oSession:Has("username")).
        Assert:IsTrue(oSession:GetInteger("pid") GT 0).
        AssertUtcExact(oSession:GetCharacter("started_at")).
        FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Id = iMySession.
        Assert:Equals(STRING(MTIME(_Connect._Connect-Time-TZ) MODULO 1000, "999"),
                      SUBSTRING(oSession:GetCharacter("started_at"), 21, 3)).
        /* The tests use shared memory */
        Assert:IsFalse(oSession:Has("client_address")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID StatsOfOneSession():

        DEFINE VARIABLE cStartedAt AS CHARACTER NO-UNDO.

        Assert:Equals(200, GetSessionStats(STRING(iMySession))).
        Assert:Equals(7, oHandler:Body:GetJsonArray("tables"):Length).

        /* Clients compare it with the list of sessions */
        cStartedAt = oHandler:Body:GetCharacter("session_started_at").
        oHandler:Get("/api/databases/~{db_id~}/sessions", "testdb", "").
        Assert:Equals(FindSession(iMySession):GetCharacter("started_at"), cStartedAt).

    END METHOD.

    /* Both sessions are connected, so a mix-up of their numbers would show */
    @Test.
    METHOD PUBLIC VOID KeepsSessionsApart():

        DEFINE VARIABLE cPath     AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iOther    AS INTEGER   NO-UNDO.
        DEFINE VARIABLE iMine     AS INT64     NO-UNDO.
        DEFINE VARIABLE iAll      AS INT64     NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER   NO-UNDO.

        CREATE customer.
        customer.name = "mine".
        RELEASE customer.

        GetSessionStats(STRING(iMySession)).
        iMine = FindTable("customer"):GetInt64("creates").
        oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "").
        iAll = FindTable("customer"):GetInt64("creates").

        cPath = PDBNAME("testdb") + "-other-session".
        OS-COMMAND NO-WAIT VALUE(SUBSTITUTE('"&1/bin/_progres" -b -db "&2" -p "&3" -param "&4"',
            OS-GETENV("DLC"), PDBNAME("testdb"), SEARCH("other-session.p"), cPath)).
        DO i = 1 TO 20 WHILE SEARCH(cPath + ".ready") EQ ?:
            PAUSE 1 NO-MESSAGE.
        END.
        INPUT FROM VALUE(cPath + ".ready").
        IMPORT iOther.
        INPUT CLOSE.
        Assert:IsTrue(iOther NE iMySession).

        Assert:Equals(200, GetSessionStats(STRING(iOther))).
        Assert:Equals(INT64(5), FindTable("customer"):GetInt64("creates")).

        Assert:Equals(200, GetSessionStats(STRING(iMySession))).
        Assert:Equals(iMine, FindTable("customer"):GetInt64("creates")).

        oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "").
        Assert:Equals(iAll + 5, FindTable("customer"):GetInt64("creates")).

        oHandler:Get("/api/databases/~{db_id~}/sessions", "testdb", "").
        Assert:IsTrue(VALID-OBJECT(FindSession(iOther))).

        FINALLY:
            OUTPUT TO VALUE(cPath + ".stop").
            OUTPUT CLOSE.
        END FINALLY.

    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReadsAgainIfStatisticsAreResetMeanwhile():
        oHandler:Resets = 1.
        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "")).
        /* Fails for the time before the reset, which is too old */
        AssertUtcExact(oHandler:Body:GetCharacter("counting_since")).
        Assert:Equals(7, oHandler:Body:GetJsonArray("tables"):Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID FailsIfStatisticsAreResetDuringBothReads():

        DEFINE VARIABLE iStatus AS INTEGER NO-UNDO.

        oHandler:Resets = 3.
        DO ON ERROR UNDO, THROW:
            oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "").
            CATCH oError AS Progress.Lang.AppError:
                /* PASOE does this with an error from HandleGet */
                iStatus = oHandler:Fail(oError).
            END CATCH.
        END.
        Assert:Equals(500, iStatus).
        Assert:Equals("Internal server error", oHandler:Body:GetCharacter("error")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID SessionThatEndsMeanwhileHasNoTables():
        oHandler:SessionEnds = TRUE.
        Assert:Equals(200, GetSessionStats(STRING(iMySession))).
        Assert:Equals(0, oHandler:Body:GetJsonArray("tables"):Length).
        Assert:IsFalse(oHandler:Body:Has("session_started_at")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID UnknownSessionHasNoTables():
        Assert:Equals(200, GetSessionStats("999999")).
        Assert:Equals(0, oHandler:Body:GetJsonArray("tables"):Length).
        Assert:Equals(200, GetSessionStats("999999&indexes=true")).
        Assert:Equals(0, oHandler:Body:GetJsonArray("tables"):Length).

        /* OpenEdge also has records for connections that are not in use */
        FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Usr EQ ?.
        Assert:Equals(200, GetSessionStats(STRING(_Connect._Connect-Id))).
        Assert:Equals(0, oHandler:Body:GetJsonArray("tables"):Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesInvalidSessionIds():

        DEFINE VARIABLE cInvalid AS CHARACTER NO-UNDO INITIAL ",%20,0,-1,%2B1,1-,0.6,1.6,1e1,abc,99999999999".
        DEFINE VARIABLE i        AS INTEGER   NO-UNDO.

        DO i = 1 TO NUM-ENTRIES(cInvalid):
            Assert:Equals(ENTRY(i, cInvalid) + " 400",
                          SUBSTITUTE("&1 &2", ENTRY(i, cInvalid), GetSessionStats(ENTRY(i, cInvalid)))).
            Assert:Equals("Invalid session_id", oHandler:Body:GetCharacter("error")).
        END.

    END METHOD.

    @Test.
    METHOD PUBLIC VOID UnknownDatabase():
        Assert:Equals(404, oHandler:Get("/api/databases/~{db_id~}/stats", "nosuchdb", "")).
        Assert:Equals("Database not found", oHandler:Body:GetCharacter("error")).
        Assert:Equals(404, oHandler:Get("/api/databases/~{db_id~}/sessions", "nosuchdb", "")).
        Assert:Equals("Database not found", oHandler:Body:GetCharacter("error")).
        Assert:Equals(404, oHandler:Get("/api/databases/~{db_id~}/indexes", "nosuchdb", "")).
        Assert:Equals("Database not found", oHandler:Body:GetCharacter("error")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID UnknownAddress():
        Assert:Equals(404, oHandler:Get("/api/other", "", "")).
        Assert:Equals("Not found", oHandler:Body:GetCharacter("error")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID MethodNotAllowed():
        Assert:Equals(405, oHandler:NotAllowed()).
        Assert:Equals("Method not allowed", oHandler:Body:GetCharacter("error")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ErrorsDoNotRevealDetails():
        Assert:Equals(500, oHandler:Fail(NEW Progress.Lang.AppError("internal detail", 1))).
        Assert:Equals("Internal server error", oHandler:Body:GetCharacter("error")).
    END METHOD.

    METHOD PRIVATE INTEGER GetSessionStats ( INPUT pcSessionId AS CHARACTER ):
        RETURN oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "?session_id=" + pcSessionId).
    END METHOD.

    METHOD PRIVATE JsonObject FindSession ( INPUT piSessionId AS INTEGER ):

        DEFINE VARIABLE oSessions AS JsonArray NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER   NO-UNDO.

        oSessions = oHandler:Body:GetJsonArray("sessions").
        DO i = 1 TO oSessions:Length:
            IF oSessions:GetJsonObject(i):GetInteger("session_id") EQ piSessionId THEN
                RETURN oSessions:GetJsonObject(i).
        END.
        UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("Session &1 is missing", piSessionId), 0).

    END METHOD.

    METHOD PRIVATE JsonObject FindIndex ( INPUT pcTable AS CHARACTER, INPUT pcIndex AS CHARACTER ):

        DEFINE VARIABLE oIndexes AS JsonArray NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER   NO-UNDO.

        oIndexes = FindTable(pcTable):GetJsonArray("indexes").
        DO i = 1 TO oIndexes:Length:
            IF oIndexes:GetJsonObject(i):GetCharacter("index_name") EQ pcIndex THEN
                RETURN oIndexes:GetJsonObject(i).
        END.
        UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("Index &1 of &2 is missing", pcIndex, pcTable), 0).

    END METHOD.

    METHOD PRIVATE JsonObject FindTable ( INPUT pcTable AS CHARACTER ):

        DEFINE VARIABLE oTables AS JsonArray NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.

        oTables = oHandler:Body:GetJsonArray("tables").
        DO i = 1 TO oTables:Length:
            IF oTables:GetJsonObject(i):GetCharacter("table_name") EQ pcTable THEN
                RETURN oTables:GetJsonObject(i).
        END.
        UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("Table &1 is missing", pcTable), 0).

    END METHOD.

    /* The right moment in the right format, such as 2024-03-01T14:22:00Z. A session may have started a while ago */
    METHOD PRIVATE VOID AssertUtc ( INPUT pcTimestamp AS CHARACTER ):

        DEFINE VARIABLE iAge AS INT64 NO-UNDO.

        Assert:Equals(20, LENGTH(pcTimestamp)).
        Assert:Equals("Z", SUBSTRING(pcTimestamp, 20)).
        /* DATETIME-TZ(text) would depend on the date format of the session */
        iAge = INTERVAL(NOW, DATETIME-TZ(
            INTEGER(SUBSTRING(pcTimestamp, 6, 2)), INTEGER(SUBSTRING(pcTimestamp, 9, 2)), INTEGER(SUBSTRING(pcTimestamp, 1, 4)),
            INTEGER(SUBSTRING(pcTimestamp, 12, 2)), INTEGER(SUBSTRING(pcTimestamp, 15, 2)), INTEGER(SUBSTRING(pcTimestamp, 18, 2)),
            0, 0), "seconds").
        Assert:IsTrue(iAge GE 0 AND iAge LT 600).

    END METHOD.

    /* The same with milliseconds, such as 2024-03-01T14:22:00.123Z */
    METHOD PRIVATE VOID AssertUtcExact ( INPUT pcTimestamp AS CHARACTER ):
        Assert:Equals(24, LENGTH(pcTimestamp)).
        Assert:Equals(".", SUBSTRING(pcTimestamp, 20, 1)).
        Assert:Equals("Z", SUBSTRING(pcTimestamp, 24)).
        AssertUtc(SUBSTRING(pcTimestamp, 1, 19) + "Z").
    END METHOD.

END CLASS.
