USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS SelectionTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    METHOD PRIVATE VOID SetSessions ( INPUT pcList AS CHARACTER ):
        oApp:Selection:SetSessions(CAST(NEW ObjectModelParser():Parse(REPLACE(pcList, "'", '"')), JsonArray)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RemembersASession():
        oApp = NEW TestApp().
        oApp:Servers:SelectServer(Servers:LocalId).
        SetSessions("[~{'session_id':7,'started_at':'A'~},~{'session_id':8~}]").
        oApp:Selection:SelectSession(9).
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
        Assert:Equals("A", oApp:Selection:SessionStart).
        Assert:IsFalse(VALID-OBJECT(oApp:Selection:GetSession())).
        SetSessions("[~{'session_id':7,'started_at':'A'~}]").
        Assert:IsTrue(VALID-OBJECT(oApp:Selection:GetSession())).
        oApp:Selection:SelectSession(?).
        oApp:Restart().
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReturnsToAllSessionsWhenTheSessionEnds():
        oApp = NEW TestApp().
        SetSessions("[~{'session_id':7~},~{'session_id':8~}]").
        oApp:Selection:SelectSession(7).
        SetSessions("[~{'session_id':8~}]").
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsApartSessionsWithTheSameNumber():
        oApp = NEW TestApp().
        oApp:Servers:SelectServer(Servers:LocalId).
        SetSessions("[~{'session_id':7,'started_at':'2024-03-01T14:22:00.100Z'~}]").
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        SetSessions("[~{'session_id':7,'started_at':'2024-03-01T14:22:00.200Z'~}]").
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LearnsTheStartOfASession():
        DEFINE VARIABLE cVersion AS CHARACTER NO-UNDO.
        oApp = NEW TestApp("~{'lastSession':~{'session_id':7~}~}").
        cVersion = oApp:Selection:Version.
        SetSessions("[~{'session_id':7,'started_at':'A'~}]").
        Assert:Equals("A", oApp:Selection:SessionStart).
        Assert:Equals(cVersion, oApp:Selection:Version).
        SetSessions("[~{'session_id':7,'started_at':'B'~}]").
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
        Assert:IsTrue(oApp:Selection:Version NE cVersion).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SkipsSessionsWithoutANumber():
        oApp = NEW TestApp().
        SetSessions("[~{'session_id':0~},~{'session_id':-1~},~{'session_id':1.5~},~{'session_id':'2'~},~{'session_id':9223372036854775808~},null,3,~{~},~{'session_id':4,'username':null~}]").
        Assert:Equals(2, oApp:Selection:Sessions:Length).
        oApp:Selection:SetSessions(?).
        Assert:Equals(0, oApp:Selection:Sessions:Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ChecksTheSavedDatabase():
        oApp = NEW TestApp("~{'lastDatabase':'sales'~}").
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:IsFalse(VALID-OBJECT(oApp:Selection:GetDatabase())).
        oApp:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"sales"~},~{"x":1~}]'), JsonArray)).
        Assert:IsTrue(VALID-OBJECT(oApp:Selection:GetDatabase())).
        Assert:Equals(1, oApp:Selection:Databases:Length).
        Assert:IsFalse(oApp:Selection:SelectDatabase("none")).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        oApp:Selection:SetDatabases(CAST(NEW ObjectModelParser():Parse('[~{"db_id":"stock"~}]'), JsonArray)).
        Assert:IsTrue(oApp:Selection:DatabaseId EQ ?).
    END METHOD.

END CLASS.
