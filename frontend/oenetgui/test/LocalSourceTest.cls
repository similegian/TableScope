/* Against the test database of the backend, which this session is connected to */

USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS LocalSourceTest IMPLEMENTS IReplyHandler:

    {tablescope/ttIndex.i &access="PRIVATE" &name="ttIndex"}
    DEFINE PRIVATE VARIABLE oReply AS Reply NO-UNDO.

    METHOD PUBLIC VOID HandleReply ( INPUT poReply AS Reply ):
        oReply = poReply.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AnswersLikeAServer():

        DEFINE VARIABLE iSession AS INT64 NO-UNDO.

        Ask("health", ?, ?).
        Assert:Equals("1", oReply:Body:GetCharacter("version")).
        Ask("databases", ?, ?).
        Assert:Equals("testdb", oReply:Body:GetJsonArray("databases"):GetJsonObject(1):GetCharacter("db_id")).
        /* Without the path */
        Assert:Equals("testdb", oReply:Body:GetJsonArray("databases"):GetJsonObject(1):GetCharacter("label")).
        Ask("sessions", "testdb", ?).
        Assert:IsTrue(oReply:Body:GetJsonArray("sessions"):Length GT 0).
        iSession = oReply:Body:GetJsonArray("sessions"):GetJsonObject(1):GetInt64("session_id").
        Ask("stats", "testdb", ?).
        Assert:IsTrue(oReply:Body:GetJsonArray("tables"):Length GT 0).
        Ask("stats", "testdb", iSession).
        Assert:IsTrue(oReply:Body:Has("session_started_at")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsTheIndexesLikeAServer():

        DEFINE VARIABLE oApp       AS TestApp   NO-UNDO.
        DEFINE VARIABLE oConnector AS Connector NO-UNDO.
        DEFINE VARIABLE oMonitor   AS Monitor   NO-UNDO.
        DEFINE VARIABLE iSession   AS INT64     NO-UNDO.
        DEFINE VARIABLE cNote       AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iNotCounted AS INTEGER   NO-UNDO.

        oApp       = NEW TestApp("~{'prefs':~{'indexActivity':true~}~}").
        oConnector = NEW Connector(oApp:Servers, oApp:Selection, NEW SourceFinder(oApp:Servers)).
        oMonitor   = NEW Monitor(oApp:Servers, oApp:Selection, oApp:Preferences, oApp:Marks, NEW SourceFinder(oApp:Servers)).
        oConnector:Start(TRUE).
        oMonitor:Open().
        Assert:IsTrue(oMonitor:IndexActivity).
        oMonitor:GetSection("customer", OUTPUT TABLE ttIndex, OUTPUT cNote, OUTPUT iNotCounted).
        FIND ttIndex WHERE ttIndex.index_name EQ "name".
        Assert:IsTrue(ttIndex.is_primary).
        Assert:Equals("name", ttIndex.field_names).
        Assert:IsTrue(ttIndex.reads NE ?).

        /* For one session too, and for a reset */
        Ask("sessions", "testdb", ?).
        iSession = oReply:Body:GetJsonArray("sessions"):GetJsonObject(1):GetInt64("session_id").
        NEW LocalSource():Send(NEW Request("stats", "testdb", iSession, 1, TRUE), THIS-OBJECT).
        Assert:IsTrue(oReply:Body:GetJsonArray("tables"):GetJsonObject(1):Has("indexes")).
        NEW LocalSource():Send(NEW Request("baseline", "testdb", ?, 1, TRUE), THIS-OBJECT).
        Assert:IsTrue(oReply:Body:GetJsonArray("tables"):GetJsonObject(1):Has("indexes")).

    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysThatADatabaseIsGone():
        Ask("stats", "none", ?).
        Assert:Equals("local", oReply:Outcome).
        Assert:IsTrue(oReply:DescribeFailure() BEGINS "The database cannot be read").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID FeedsTheMonitor():

        DEFINE VARIABLE oApp       AS TestApp   NO-UNDO.
        DEFINE VARIABLE oConnector AS Connector NO-UNDO.
        DEFINE VARIABLE oMonitor   AS Monitor   NO-UNDO.

        oApp       = NEW TestApp().
        oConnector = NEW Connector(oApp:Servers, oApp:Selection, NEW SourceFinder(oApp:Servers)).
        oMonitor   = NEW Monitor(oApp:Servers, oApp:Selection, oApp:Preferences, oApp:Marks, NEW SourceFinder(oApp:Servers)).
        oConnector:Start(TRUE).
        Assert:Equals("monitor", oConnector:Screen).
        oMonitor:Open().
        Assert:IsTrue(oMonitor:HasData).
        Assert:IsFalse(oMonitor:Loading).
        Assert:IsTrue(oMonitor:View:TableCount GT 0).

    END METHOD.

    METHOD PRIVATE VOID Ask ( INPUT pcKind AS CHARACTER, INPUT pcDatabase AS CHARACTER, INPUT piSession AS INT64 ):
        NEW LocalSource():Send(NEW Request(pcKind, pcDatabase, piSession, 1), THIS-OBJECT).
    END METHOD.

END CLASS.
