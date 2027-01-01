USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS ConnectorTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID ShowsTheServersTheFirstTime():
        oApp = NEW TestApp().
        oApp:Connector:Start(FALSE).
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:Equals(0, oApp:Server:CountAsked("health")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID OpensTheDatabasesOfThisSessionTheFirstTime():
        oApp = NEW TestApp().
        oApp:Connector:Start(TRUE).
        Assert:Equals(Servers:LocalId, oApp:Server:AskedServer).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sports'~}]~}").
        oApp:Server:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals("monitor", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID PrefersTheLastServerToTheDatabasesOfThisSession():
        oApp = NEW TestApp().
        oApp:Servers:SelectServer(oApp:AddServer("alpha")).
        oApp:Restart().
        oApp:Connector:Start(TRUE).
        Assert:Equals(oApp:GetServerId("alpha"), oApp:Server:AskedServer).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysThatThisSessionHasNoDatabase():
        oApp = NEW TestApp("~{'lastServerId':'local'~}").
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[]~}").
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:Equals("This session is not connected to a database.", oApp:Connector:ErrorMessage).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReturnsToTheLastSelection():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        Assert:Equals("alpha", oApp:Connector:ConnectingTo).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~},~{'db_id':'stock'~}]~}").
        oApp:AnswerSessions().
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:ConnectingTo).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LetsTheUserChooseIfTheLastDatabaseIsGone():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'a'~},~{'db_id':'b'~}]~}").
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:ErrorMessage).
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheSelectionIfTheServerIsGoneAndReturnsLater():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:RefuseWith("health", "unreachable", 0).
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:Equals('Could not connect to "alpha". The server cannot be reached.', oApp:Connector:ErrorMessage).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        /* Connecting again returns to the same place */
        oApp:Connector:ConnectServer(oApp:GetServerId("alpha")).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~},~{'db_id':'stock'~}]~}").
        oApp:AnswerSessions().
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysWhyItCannotReturn():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'2'~}").
        Assert:Equals('"alpha" uses API version 2, which may be incompatible with this client.', oApp:Connector:ErrorMessage).
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:RefuseWith("databases", "http", 500).
        Assert:IsTrue(oApp:Connector:ErrorMessage MATCHES "*answered with an error (500)*").
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[]~}").
        Assert:Equals('No databases are configured for "alpha".', oApp:Connector:ErrorMessage).
        Assert:Equals("servers", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheSelectionIfTheDatabasesAreDamaged():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':5~}]~}").
        Assert:Equals('Could not connect to "alpha". The server sent an answer that the app does not understand.', oApp:Connector:ErrorMessage).
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    /* The server knows the last database, but cannot read it */
    METHOD PRIVATE VOID StartWithoutTheLastDatabase ( INPUT pcOthers AS CHARACTER ):
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[" + pcOthers + "],'unavailable_db_ids':['sales']~}").
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:ConnectingTo).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsADatabaseThatCannotBeReadNow():
        StartWithoutTheLastDatabase("~{'db_id':'stock'~}").
        Assert:Equals('The database "sales" cannot be read now. Try again, or choose another one.', oApp:Connector:UnavailableMessage).
        /* Still not there */
        oApp:Connector:ShowDatabases().
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'stock'~}],'unavailable_db_ids':['sales']~}").
        Assert:Equals("databases", oApp:Connector:Screen).
        /* Back again */
        oApp:Connector:ShowDatabases().
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~},~{'db_id':'stock'~}]~}").
        oApp:AnswerSessions().
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:UnavailableMessage).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LetsTheUserChooseAnotherDatabaseMeanwhile():
        StartWithoutTheLastDatabase("~{'db_id':'stock'~}").
        oApp:Connector:ChooseDatabase("stock").
        oApp:AnswerSessions().
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals("stock", oApp:Selection:DatabaseId).
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReturnsToADatabaseThatCannotBeReadByWayOfTheServers():
        StartWithoutTheLastDatabase("").
        Assert:Equals('The database "sales" cannot be read now. Try again in a moment.', oApp:Connector:UnavailableMessage).
        oApp:Connector:ShowServers().
        Assert:Equals("", oApp:Connector:UnavailableMessage).
        oApp:Connector:ConnectServer(oApp:GetServerId("alpha")).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~}]~}").
        oApp:AnswerSessions().
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
    END METHOD.

    /* The last one was removed, and the server cannot read the others */
    @Test.
    METHOD PUBLIC VOID SaysThatNoDatabaseCanBeRead():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[],'unavailable_db_ids':['a','b']~}").
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:Equals('None of the databases of "alpha" can be read now. Try again in a moment.', oApp:Connector:UnavailableMessage).
        Assert:IsTrue(oApp:Selection:DatabaseId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesADamagedListOfUnavailableDatabases():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Connector:ShowDatabases().
        oApp:Server:Answer("databases", "~{'databases':[],'unavailable_db_ids':[5]~}").
        Assert:IsTrue(oApp:Connector:ErrorMessage BEGINS "Failed to load databases from the server. The server sent an answer").
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        oApp:Connector:ShowDatabases().
        Assert:Equals("", oApp:Connector:ErrorMessage).
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'stock'~}],'unavailable_db_ids':['']~}").
        Assert:IsTrue(oApp:Connector:ErrorMessage BEGINS "Failed to load databases from the server. The server sent an answer").
        Assert:Equals("sales", oApp:Selection:DatabaseId).
    END METHOD.

    /* Otherwise it would show the activity of everybody instead */
    @Test.
    METHOD PUBLIC VOID KeepsASessionThatItCannotCheck():
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 1 TO 2:
            oApp = NEW TestApp().
            oApp:OpenMonitor().
            oApp:Selection:SelectSession(7).
            oApp:Restart().
            oApp:Connector:Start(FALSE).
            oApp:Server:Answer("health", "~{'version':'1'~}").
            oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~},~{'db_id':'stock'~}]~}").
            IF i EQ 1 THEN oApp:Server:RefuseWith("sessions", "http", 500).
            ELSE oApp:Server:Answer("sessions", "~{'sessions':null~}").
            Assert:Equals("monitor", oApp:Connector:Screen).
            Assert:Equals(INT64(7), oApp:Selection:SessionId).
            oApp:Monitor:Open().
            oApp:Server:RefuseWith("sessions", "timeout", 0).
            Assert:Equals(0, oApp:Server:CountAsked("stats")).
            Assert:IsTrue(oApp:Monitor:ErrorMessage BEGINS "Could not check that the selected session is still connected").
            oApp:Monitor:Refresh().
            oApp:AnswerSessions().
            Assert:Equals(INT64(7), oApp:Server:GetLastRequest("stats"):SessionId).
        END.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LetsTheUserStopWaiting():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Restart().
        oApp:Connector:Start(FALSE).
        oApp:Connector:ShowServers().
        oApp:Server:Answer("health", "~{'version':'1'~}").
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:ErrorMessage).
        Assert:Equals(0, oApp:Server:CountAsked("databases")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID OpensASingleDatabaseWithoutAsking():
        oApp = NEW TestApp().
        oApp:Connector:ConnectServer(oApp:AddServer("alpha")).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'only'~}]~}").
        /* The monitor works without the sessions */
        oApp:Server:RefuseWith("sessions", "timeout", 0).
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals("only", oApp:Selection:DatabaseId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SelectsAServerOnlyWhenItAnswers():
        DEFINE VARIABLE cBeta AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        cBeta = oApp:AddServer("beta").
        oApp:Connector:ConnectServer(cBeta).
        oApp:Server:RefuseWith("health", "timeout", 0).
        Assert:Equals("Could not connect to the selected server. The server did not answer in time.", oApp:Connector:ErrorMessage).
        Assert:Equals(oApp:GetServerId("alpha"), oApp:Servers:ActiveId).
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        oApp:Connector:ConnectServer(cBeta).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        Assert:Equals(cBeta, oApp:Servers:ActiveId).
        Assert:IsTrue(oApp:Selection:DatabaseId EQ ?).
        Assert:Equals("databases", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheLastServerChosen():
        DEFINE VARIABLE cAlpha AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cBeta AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        cAlpha = oApp:AddServer("alpha").
        cBeta = oApp:AddServer("beta").
        oApp:Connector:ConnectServer(cAlpha).
        oApp:Connector:ConnectServer(cBeta).
        oApp:Server:AnswerFirst("health", "~{'version':'1'~}").
        Assert:Equals("beta", oApp:Connector:ConnectingTo).
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        Assert:Equals(cBeta, oApp:Servers:ActiveId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NoticesAServerThatWasRemovedMeanwhile():
        DEFINE VARIABLE cId AS CHARACTER NO-UNDO.
        oApp = NEW TestApp().
        cId = oApp:AddServer("alpha").
        oApp:Connector:ConnectServer(cId).
        oApp:Servers:RemoveServer(cId).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        Assert:Equals("This server is no longer saved.", oApp:Connector:ErrorMessage).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksBeforeUsingAnUnknownVersion():
        oApp = NEW TestApp().
        oApp:Connector:ConnectServer(oApp:AddServer("alpha")).
        oApp:Server:Answer("health", "~{'version':'2'~}").
        Assert:Equals("Server API version 2 may be incompatible with this client.", oApp:Connector:VersionWarning).
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        oApp:Connector:DismissVersionWarning().
        oApp:Connector:ConnectAnyway().
        Assert:IsTrue(oApp:Servers:ActiveId EQ ?).
        oApp:Connector:ConnectServer(oApp:GetServerId("alpha")).
        oApp:Server:Answer("health", "~{'version':'2'~}").
        oApp:Connector:ConnectAnyway().
        Assert:Equals(oApp:GetServerId("alpha"), oApp:Servers:ActiveId).
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:Equals("", oApp:Connector:VersionWarning).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheSessionOfTheCurrentDatabase():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Selection:SelectSession(7).
        oApp:Connector:ShowDatabases().
        Assert:Equals("sales", oApp:Selection:DatabaseId).
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales'~},~{'db_id':'stock'~}]~}").
        Assert:Equals("databases", oApp:Connector:Screen).
        oApp:Connector:ChooseDatabase("sales").
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
        oApp:Connector:ChooseDatabase("stock").
        oApp:AnswerSessions().
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StaysOnTheDatabasesIfTheyCannotBeLoaded():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Connector:ShowDatabases().
        oApp:Server:RefuseWith("databases", "invalid", 0).
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:IsTrue(oApp:Connector:ErrorMessage BEGINS "Failed to load databases from the server. The server sent an answer").
        Assert:Equals("sales", oApp:Selection:DatabaseId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsWhatIsMissingForTheMonitor():
        oApp = NEW TestApp().
        oApp:Connector:ShowMonitor().
        Assert:Equals("servers", oApp:Connector:Screen).
        oApp:OpenMonitor().
        oApp:Connector:ShowServers().
        oApp:Connector:ShowMonitor().
        Assert:Equals("monitor", oApp:Connector:Screen).
        /* The list of databases is not there yet after a failed start */
        oApp:Restart().
        oApp:Connector:ShowMonitor().
        Assert:Equals("databases", oApp:Connector:Screen).
        Assert:Equals(1, oApp:Server:CountAsked("databases")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ForgetsADisconnectedDatabase():
        oApp = NEW TestApp().
        oApp:Connector:Start(TRUE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'a'~},~{'db_id':'b'~}]~}").
        oApp:Connector:ChooseDatabase("a").
        oApp:AnswerSessions().
        oApp:Selection:SelectSession(7).
        oApp:Connector:ForgetLocalDatabase("b").
        Assert:Equals("a", oApp:Selection:DatabaseId).
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
        oApp:Connector:ForgetLocalDatabase("a").
        Assert:IsTrue(oApp:Selection:DatabaseId EQ ?).
        Assert:IsTrue(oApp:Selection:SessionId EQ ?).
        Assert:Equals(0, oApp:Selection:Databases:Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheDatabaseOfAServerWhenALocalOneGoes():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Connector:ForgetLocalDatabase("sales").
        Assert:Equals("sales", oApp:Selection:DatabaseId).
    END METHOD.

END CLASS.
