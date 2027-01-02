USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS IndexActivityTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID AsksForIndexesOnlyWhileSwitchedOn():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").
        Assert:IsTrue(oApp:Monitor:IndexSupported).
        Assert:IsFalse(oApp:Monitor:IndexActivity).
        Assert:IsFalse(oApp:Server:GetLastRequest("stats"):Indexes).
        Assert:Equals(0, oApp:Server:CountAsked("indexes")).

        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        Assert:Equals(1, oApp:Server:CountAsked("indexes")).
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):Indexes).
        oApp:AnswerIndexes().
        /* The names only once */
        oApp:Load("a:1:0:0:0/pk=1").
        Assert:Equals(1, oApp:Server:CountAsked("indexes")).

        oApp:Monitor:ChooseIndexActivity(FALSE).
        oApp:Load("a:1:0:0:0").
        Assert:IsFalse(oApp:Server:GetLastRequest("stats"):Indexes).
        /* And again when switched on again */
        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        Assert:Equals(2, oApp:Server:CountAsked("indexes")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RemembersTheToggle():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:Restart().
        Assert:IsTrue(oApp:Preferences:IndexActivity).
        oApp:Connector:Start(FALSE).
        oApp:Server:Answer("health", "~{'version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales','index_activity':true~}]~}").
        oApp:AnswerSessions().
        oApp:Monitor:Open().
        oApp:AnswerSessions().
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):Indexes).
        Assert:Equals(1, oApp:Server:CountAsked("indexes")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksNothingOfAServerThatCannot():
        oApp = NEW TestApp("~{'prefs':~{'indexActivity':true~}~}").
        oApp:OpenMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").
        Assert:IsFalse(oApp:Monitor:IndexSupported).
        Assert:IsFalse(oApp:Monitor:IndexActivity).
        oApp:Monitor:ResetBaseline().
        Assert:IsFalse(oApp:Server:GetLastRequest("stats"):Indexes).
        Assert:Equals(0, oApp:Server:CountAsked("indexes")).
        Assert:Equals(0, oApp:Server:CountAsked("baseline")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsTheIndexesOfATable():
        OpenSwitchedOn().
        oApp:AnswerStats("a:7:0:0:0/name=2/pk=5,b:0:0:0:0/pk=0,c:0:0:0:0").
        Assert:Equals("pk (pu) 5 [id], name 2 [name, town]", oApp:GetSection("a")).
        Assert:Equals("pk (u) 0 []", oApp:GetSection("b")).
        Assert:Equals(" none", oApp:GetSection("c")).
        /* Newer than the list */
        Assert:Equals(" unknown", oApp:GetSection("d")).
        oApp:Monitor:HideInactive(TRUE).
        Assert:Equals(" idle", oApp:GetSection("b")).
        Assert:Equals("pk (pu) 5 [id], name 2 [name, town]", oApp:GetSection("a")).
        /* An index of the list that the stats do not have is unknown, and not unused */
        oApp:Load("a:7:0:0:0/pk=5").
        Assert:Equals("pk (pu) 5 [id], name ? [name, town]", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysWhichIndexesAreNotCounted():
        OpenSwitchedOn().
        oApp:AnswerStats("a:7:0:0:0/name=0x/pk=5").
        Assert:Equals("pk (pu) 5 [id], name - [name, town] 1 not counted", oApp:GetSection("a")).
        oApp:Monitor:HideInactive(TRUE).
        Assert:Equals("pk (pu) 5 [id] 1 not counted", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ComparesWithTheChosenWindow():
        OpenSwitchedOn().
        /* As for the tables, the first data counts from zero */
        oApp:Monitor:ChooseWindow("since_last_refresh").
        oApp:Monitor:HideInactive(FALSE).
        oApp:AnswerStats("a:10:0:0:0/name=4/pk=6").
        Assert:Equals("pk (pu) 6 [id], name 4 [name, town]", oApp:GetSection("a")).
        oApp:Load("a:13:0:0:0/name=4/pk=9").
        Assert:Equals("pk (pu) 3 [id], name 0 [name, town]", oApp:GetSection("a")).
        oApp:Monitor:ChooseWindow("since_database_start").
        Assert:Equals("pk (pu) 9 [id], name 4 [name, town]", oApp:GetSection("a")).
        oApp:Monitor:ChooseWindow("since_reset").
        Assert:Equals("pk (pu) 9 [id], name 4 [name, town]", oApp:GetSection("a")).
        oApp:Monitor:ResetBaseline().
        Assert:Equals(0, oApp:Server:CountAsked("baseline")).
        /* A counter that goes down is no activity */
        oApp:Load("a:14:0:0:0/name=1/pk=11").
        Assert:Equals("pk (pu) 2 [id], name 0 [name, town]", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ResetReadsTheIndexesEvenWhileSwitchedOff():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        Assert:Equals(1, oApp:Server:CountAsked("baseline")).
        Assert:IsTrue(oApp:Server:GetLastRequest("baseline"):Indexes).
        /* The database went on since the last data. Tables and indexes both count from this reading */
        oApp:Server:Answer("baseline", TestApp:BuildStats("a:11:0:0:0/name=4/pk=6", "")).
        Assert:Equals("a 0/0/0/0/0", oApp:GetShown()).

        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        oApp:AnswerIndexes().
        oApp:AnswerStats("a:13:0:0:0/name=4/pk=8").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
        Assert:Equals("pk (pu) 2 [id], name 0 [name, town]", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsWhetherAResetIsDone():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        Assert:Equals("reading", oApp:Monitor:ResetReading).
        oApp:Server:Answer("baseline", TestApp:BuildStats("a:11:0:0:0/pk=6", "")).
        Assert:Equals("done", oApp:Monitor:ResetReading).
        /* Until the next refresh */
        oApp:Load("a:12:0:0:0").
        Assert:Equals("", oApp:Monitor:ResetReading).

        oApp:Monitor:ResetBaseline().
        oApp:Server:RefuseWith("baseline", "timeout", 0).
        Assert:Equals("failed", oApp:Monitor:ResetReading).
        Assert:Equals("2024-03-01T14:22:00Z", oApp:Monitor:ResetFrom).
        /* Until the next reset or selection */
        oApp:Load("a:12:0:0:0").
        Assert:Equals("failed", oApp:Monitor:ResetReading).
        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        Assert:Equals("", oApp:Monitor:ResetReading).
    END METHOD.

    /* As when the account loses the right to read the index statistics for a moment */
    @Test.
    METHOD PUBLIC VOID DoesNotStartFromAReadingWithoutTheIndexes():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:100:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Server:Answer("baseline", TestApp:BuildStats("a:130:0:0:0", "")).
        Assert:Equals("failed", oApp:Monitor:ResetReading).

        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        oApp:AnswerIndexes().
        oApp:AnswerStats("a:137:0:0:0/name=4/pk=500").
        Assert:Equals("a 37/0/0/0/37", oApp:GetShown()).
        Assert:Equals("name ? [name, town], pk (pu) ? [id]", oApp:GetSection("a")).
    END METHOD.

    /* Asked for, but left out, is not the same as no indexes */
    @Test.
    METHOD PUBLIC VOID ComparesNothingWithCountersWithoutIndexes():
        OpenSwitchedOn().
        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Server:RefuseWith("baseline", "timeout", 0).
        oApp:Load("a:12:0:0:0/name=4/pk=500").
        Assert:Equals("name ? [name, town], pk (pu) ? [id]", oApp:GetSection("a")).
        oApp:Monitor:ChooseWindow("since_last_refresh").
        oApp:Monitor:HideInactive(FALSE).
        Assert:Equals("name ? [name, town], pk (pu) ? [id]", oApp:GetSection("a")).
    END METHOD.

    /* As when the selected session has just ended. Nothing would be left to compare with */
    @Test.
    METHOD PUBLIC VOID KeepsTheResetIfTheReadingHasNoTables():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Server:Answer("baseline", TestApp:BuildStats("", "")).
        oApp:Load("a:12:0:0:0").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsNothingSinceAResetThatCouldNotReadTheIndexes():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Server:RefuseWith("baseline", "timeout", 0).
        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        oApp:AnswerIndexes().
        oApp:AnswerStats("a:12:0:0:0/name=4/pk=8").
        Assert:Equals("name ? [name, town], pk (pu) ? [id]", oApp:GetSection("a")).
        /* The tables count from the last data before the reset */
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
        /* Until the next one */
        oApp:Monitor:ResetBaseline().
        Assert:Equals("name 0 [name, town], pk (pu) 0 [id]", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID CountsIndexesFromZeroAfterARestart():
        OpenSwitchedOn().
        oApp:AnswerStats("a:10:0:0:0/name=4/pk=6", ",'counting_since':'A'").
        oApp:Monitor:ResetBaseline().
        oApp:Monitor:Refresh().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0/name=1/pk=1", ",'counting_since':'B'").
        Assert:Equals("name 1 [name, town], pk (pu) 1 [id]", oApp:GetSection("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TakesATableWithIndexReadsAsActive():
        OpenSwitchedOn().
        oApp:AnswerStats("a:0:0:0:0/pk=1,b:0:0:0:0/pk=0").
        oApp:Monitor:HideInactive(TRUE).
        Assert:Equals("a 0/0/0/0/0", oApp:GetShown()).
        /* Only while switched on */
        oApp:Monitor:ChooseIndexActivity(FALSE).
        Assert:Equals("", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTablesOpenUntilAnotherDatabaseIsChosen():
        OpenSwitchedOn().
        oApp:AnswerStats("a:1:0:0:0/pk=1,b:1:0:0:0/pk=1").
        oApp:Monitor:ToggleSection("a").
        oApp:Monitor:ToggleSection("b").
        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        Assert:IsTrue(oApp:Monitor:IsSectionOpen("a")).
        Assert:IsTrue(oApp:Monitor:IsSectionOpen("b")).
        /* The names are of the database, not of the session */
        Assert:Equals(1, oApp:Server:CountAsked("indexes")).
        Assert:Equals(INT64(7), oApp:Server:GetLastRequest("stats"):SessionId).
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):Indexes).
        oApp:Monitor:CloseScreen().
        oApp:Connector:ChooseDatabase("stock").
        oApp:AnswerSessions().
        oApp:Monitor:Open().
        oApp:AnswerSessions().
        Assert:IsFalse(oApp:Monitor:IsSectionOpen("a")).
        Assert:Equals(2, oApp:Server:CountAsked("indexes")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ClosesTablesForTheSameDatabaseOfAnotherServer():
        OpenSwitchedOn().
        oApp:AnswerStats("a:1:0:0:0/pk=1").
        oApp:Monitor:ToggleSection("a").
        oApp:Monitor:CloseScreen().
        oApp:Connector:ConnectServer(oApp:AddServer("beta")).
        oApp:Server:Answer("health", "~{'status':'ok','version':'1'~}").
        oApp:Server:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales','index_activity':true~}]~}").
        oApp:Connector:ChooseDatabase("sales").
        oApp:AnswerSessions().
        oApp:Monitor:Open().
        oApp:AnswerSessions().
        Assert:IsFalse(oApp:Monitor:IsSectionOpen("a")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TriesToLoadTheNamesAgain():
        oApp = NEW TestApp().
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:ChooseIndexActivity(TRUE).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0/pk=1").
        Assert:Equals(" loading", oApp:GetSection("a")).
        oApp:Server:RefuseWith("indexes", "http", 500).
        Assert:Equals("Could not load the indexes. The server answered with an error (500).", oApp:Monitor:IndexError).
        Assert:Equals(" failed", oApp:GetSection("a")).
        oApp:Load("a:1:0:0:0/pk=1").
        Assert:Equals(2, oApp:Server:CountAsked("indexes")).
        /* The error stays while it is tried again, so that the banner does not flicker */
        Assert:Equals("Could not load the indexes. The server answered with an error (500).", oApp:Monitor:IndexError).
        oApp:Server:Answer("indexes", "~{'tables':[~{'table_name':'a'~}]~}").
        Assert:IsTrue(oApp:Monitor:IndexError MATCHES "*does not understand*").
        oApp:Load("a:1:0:0:0/pk=1").
        oApp:AnswerIndexes().
        Assert:Equals("", oApp:Monitor:IndexError).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesDamagedIndexCounters():
        DEFINE VARIABLE c AS CHARACTER NO-UNDO EXTENT 7 INITIAL ["null", "5", "[null]", "[~{'reads':1~}]",
            "[~{'index_name':'pk','reads':-1~}]", "[~{'index_name':'pk','reads':'1'~},~{'index_name':'x','reads':'y'~}]",
            "[~{'index_name':'pk','reads':1~},~{'index_name':'pk','reads':2~}]"].
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        OpenSwitchedOn().
        oApp:AnswerStats("a:1:0:0:0/pk=1").
        DO i = 1 TO EXTENT(c):
            oApp:Load("a:1:0:0:0/pk=1").
            oApp:Monitor:Refresh().
            oApp:AnswerSessions().
            oApp:Server:Answer("stats", "~{'timestamp':'T','tables':[~{'table_name':'a','reads':9,'creates':0,'updates':0,'deletes':0,"
                + "'indexes':" + c[i] + "~}]~}").
            Assert:IsTrue(oApp:Monitor:Stale).
            Assert:Equals("a 1/0/0/0/1", oApp:GetShown()).
        END.
    END METHOD.

    /* On the monitor screen with the indexes switched on, their names loaded, and no stats yet */
    METHOD PRIVATE VOID OpenSwitchedOn():
        oApp = NEW TestApp("~{'prefs':~{'indexActivity':true~}~}").
        oApp:OpenIndexedMonitor().
        oApp:AnswerSessions().
        oApp:AnswerIndexes().
    END METHOD.

END CLASS.
