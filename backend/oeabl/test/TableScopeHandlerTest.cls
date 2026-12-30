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

        oDatabase = oHandler:Body:GetJsonArray("databases"):GetJsonObject(1).
        Assert:Equals("testdb",   oDatabase:GetCharacter("db_id")).
        Assert:Equals("OpenEdge", oDatabase:GetCharacter("platform")).
        Assert:Equals("PROGRESS", oDatabase:GetCharacter("type")).
        Assert:IsTrue(oDatabase:GetCharacter("label") GT "").

    END METHOD.

    @Test.
    METHOD PUBLIC VOID Stats():

        DEFINE VARIABLE oTable AS JsonObject NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/stats", "testdb", "")).
        AssertUtc(oHandler:Body:GetCharacter("timestamp")).
        Assert:Equals(3, oHandler:Body:GetJsonArray("tables"):Length).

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
    METHOD PUBLIC VOID Sessions():

        DEFINE VARIABLE oSessions AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oSession  AS JsonObject NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER    NO-UNDO.
        DEFINE VARIABLE lFound    AS LOGICAL    NO-UNDO.

        Assert:Equals(200, oHandler:Get("/api/databases/~{db_id~}/sessions", "testdb", "")).

        oSessions = oHandler:Body:GetJsonArray("sessions").
        DO i = 1 TO oSessions:Length:
            oSession = oSessions:GetJsonObject(i).
            IF oSession:GetInteger("session_id") NE iMySession THEN NEXT.
            lFound = TRUE.
            Assert:IsTrue(oSession:Has("username")).
            Assert:IsTrue(oSession:GetInteger("pid") GT 0).
            AssertUtc(oSession:GetCharacter("started_at")).
        END.
        Assert:IsTrue(lFound).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID StatsOfOneSession():
        Assert:Equals(200, GetSessionStats(STRING(iMySession))).
        Assert:Equals(3, oHandler:Body:GetJsonArray("tables"):Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID UnknownSessionHasNoTables():
        Assert:Equals(200, GetSessionStats("999999")).
        Assert:Equals(0, oHandler:Body:GetJsonArray("tables"):Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesInvalidSessionIds():

        DEFINE VARIABLE cInvalid AS CHARACTER NO-UNDO INITIAL "0,-1,%2B1,1-,0.6,1.6,1e1,abc,99999999999".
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

END CLASS.
