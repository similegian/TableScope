USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS MonitorTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID ShowsTheBusiestTablesFirst():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        Assert:IsFalse(oApp:Monitor:HasData).
        Assert:IsTrue(oApp:Monitor:Loading).
        oApp:AnswerStats("b:1:0:0:0,c:0:0:0:0,a:1:0:0:0,d:5:4:3:2").
        Assert:Equals("d 5/4/3/2/14, a 1/0/0/0/1, b 1/0/0/0/1, c 0/0/0/0/0", oApp:GetShown()).
        Assert:Equals(INT64(7), oApp:Monitor:View:Totals[1]).
        Assert:Equals(INT64(16), oApp:Monitor:View:Totals[5]).
        Assert:Equals("2024-03-01T14:22:00Z", oApp:Monitor:LastUpdated).
        Assert:IsFalse(oApp:Monitor:Loading).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID CountsFromTheReset():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:10:1:0:0").
        oApp:Monitor:ResetBaseline().
        Assert:Equals("a 0/0/0/0/0", oApp:GetShown()).
        /* A counter that goes down counts as no activity, and a new table from zero */
        oApp:Load("a:15:0:0:0,b:2:0:0:0").
        Assert:Equals("a 5/0/0/0/5, b 2/0/0/0/2", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ComparesWithTheChosenWindow():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Load("a:12:0:0:0,b:0:0:0:0").
        oApp:Load("a:15:0:0:0,b:0:0:0:0").
        Assert:Equals("a 5/0/0/0/5, b 0/0/0/0/0", oApp:GetShown()).
        oApp:Monitor:ChooseWindow("since_database_start").
        Assert:Equals("a 15/0/0/0/15, b 0/0/0/0/0", oApp:GetShown()).
        /* This window hides inactive tables, but the user can show them again */
        oApp:Monitor:ChooseWindow("since_last_refresh").
        Assert:Equals("a 3/0/0/0/3", oApp:GetShown()).
        oApp:Monitor:HideInactive(FALSE).
        Assert:Equals("a 3/0/0/0/3, b 0/0/0/0/0", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NoticesThatCountingStartedAgain():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:100:0:0:0", ",'counting_since':'A'").
        oApp:Monitor:ResetBaseline().
        oApp:Monitor:Refresh().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:3:0:0:0", ",'counting_since':'B'").
        Assert:Equals("a 3/0/0/0/3", oApp:GetShown()).
        Assert:Equals("B", oApp:Monitor:RestartedAt).
        oApp:Monitor:ChooseWindow("since_last_refresh").
        Assert:Equals("a 3/0/0/0/3", oApp:GetShown()).
        /* The notice stays until the next reset */
        oApp:Load("a:4:0:0:0").
        Assert:Equals("B", oApp:Monitor:RestartedAt).
        oApp:Monitor:ResetBaseline().
        Assert:Equals("", oApp:Monitor:RestartedAt).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheLastDataIfARefreshFails():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:Refresh().
        oApp:AnswerSessions().
        oApp:Server:RefuseWith("stats", "http", 500).
        Assert:Equals("a 1/0/0/0/1", oApp:GetShown()).
        Assert:IsTrue(oApp:Monitor:Stale).
        Assert:Equals("Could not refresh table activity data. The server answered with an error (500).", oApp:Monitor:ErrorMessage).
        oApp:Load("a:2:0:0:0").
        Assert:IsFalse(oApp:Monitor:Stale).
        Assert:Equals("", oApp:Monitor:ErrorMessage).
    END METHOD.

    /* It does not say that the session has ended */
    @Test.
    METHOD PUBLIC VOID KeepsTheSessionIfTheListIsDamaged():
        DEFINE VARIABLE c AS CHARACTER NO-UNDO EXTENT 5 INITIAL ["null", "[null]", "[~{'session_id':0~}]", "[~{'session_id':'7'~}]", "[~{'session_id':8~},~{~}]"].
        DEFINE VARIABLE i AS INTEGER   NO-UNDO.
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().
        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:100:0:0:0").
        DO i = 1 TO EXTENT(c):
            oApp:Load("a:100:0:0:0").
            oApp:Monitor:Refresh().
            oApp:Server:Answer("sessions", "~{'sessions':" + c[i] + "~}").
            Assert:Equals(INT64(7), oApp:Selection:SessionId).
            Assert:Equals("a 100/0/0/0/100", oApp:GetShown()).
            Assert:IsTrue(oApp:Monitor:Stale).
        END.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesDamagedAnswers():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        DEFINE VARIABLE c AS CHARACTER NO-UNDO EXTENT 13 INITIAL [
            "~{~}", "~{'timestamp':'T'~}", "~{'tables':[]~}", "~{'timestamp':'','tables':[]~}", "~{'timestamp':null,'tables':[]~}",
            "~{'timestamp':'T','tables':[~{'table_name':'a','reads':1,'creates':0,'updates':0~}]~}",
            "~{'timestamp':'T','tables':[~{'table_name':'a','reads':-1,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[~{'table_name':'a','reads':1.5,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[~{'table_name':'','reads':1,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[~{'reads':1,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[~{'table_name':null,'reads':1,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[~{'table_name':'a','reads':9223372036854775808,'creates':0,'updates':0,'deletes':0~}]~}",
            "~{'timestamp':'T','tables':[null]~}"].
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        oApp:AnswerStats("a:1:0:0:0").
        DO i = 1 TO EXTENT(c):
            oApp:Load("a:1:0:0:0").
            oApp:Monitor:Refresh().
            oApp:AnswerSessions().
            oApp:Server:Answer("stats", c[i]).
            Assert:IsTrue(oApp:Monitor:Stale).
            Assert:IsFalse(oApp:Monitor:Loading).
            Assert:IsTrue(oApp:Monitor:ErrorMessage MATCHES "*does not understand*").
            Assert:Equals("a 1/0/0/0/1", oApp:GetShown()).
        END.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsTablesThatAreNotCounted():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:1:0:0:0,b:0:0:0:0:x,c:0:0:0:0:x").
        oApp:Monitor:HideInactive(TRUE).
        Assert:Equals(2, oApp:Monitor:View:NotCountedCount).
        Assert:Equals(3, oApp:Monitor:View:TableCount).
        Assert:Equals(1, oApp:Monitor:View:RowCount).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksForTheChosenSession():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:9:0:0:0").
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):SessionId EQ ?).
        oApp:Monitor:ChooseSession(7).
        /* The data of all sessions is gone at once, and the session is checked before its activity is loaded */
        Assert:IsFalse(oApp:Monitor:HasData).
        Assert:IsTrue(oApp:Monitor:Loading).
        Assert:Equals(1, oApp:Server:CountAsked("stats")).
        oApp:AnswerSessions().
        Assert:Equals(INT64(7), oApp:Server:GetLastRequest("stats"):SessionId).
        oApp:AnswerStats("a:2:0:0:0", ",'session_started_at':'2024-03-01T08:00:00.100Z'").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesTheActivityOfAnotherSession():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0", ",'session_started_at':'2024-03-01T10:00:00.000Z'").
        Assert:IsFalse(oApp:Monitor:HasData).
        Assert:IsTrue(oApp:Monitor:ErrorMessage BEGINS "The selected session has ended").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReturnsToAllSessionsWhenTheSessionEnds():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0").
        oApp:Monitor:Refresh().
        oApp:Server:Answer("sessions", "~{'sessions':[~{'session_id':7,'started_at':'2024-03-01T10:00:00.000Z'~}]~}").
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):SessionId EQ ?).
        Assert:IsFalse(oApp:Monitor:HasData).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheLastDataIfItCannotCheckTheSession():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0").
        oApp:Monitor:Refresh().
        oApp:Server:RefuseWith("sessions", "timeout", 0).
        Assert:Equals(2, oApp:Server:CountAsked("stats")).
        Assert:IsTrue(oApp:Monitor:Stale).
        Assert:IsTrue(oApp:Monitor:ErrorMessage BEGINS "Could not check that the selected session").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LoadsTheActivityWithoutTheSessions():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:Refresh().
        oApp:Server:RefuseWith("sessions", "http", 500).
        oApp:AnswerStats("a:2:0:0:0").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
        Assert:Equals(2, oApp:Selection:Sessions:Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LoadsOnlyTheListOfSessions():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        /* It is being loaded already */
        oApp:Monitor:LoadSessionList().
        Assert:Equals(2, oApp:Server:CountAsked("sessions")).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").

        oApp:Monitor:LoadSessionList().
        oApp:Monitor:LoadSessionList().
        Assert:Equals(3, oApp:Server:CountAsked("sessions")).
        Assert:IsFalse(oApp:Monitor:Loading).
        oApp:Server:Answer("sessions", "~{'sessions':[~{'session_id':9,'username':'new'~}]~}").
        Assert:Equals(1, oApp:Selection:Sessions:Length).
        Assert:Equals(1, oApp:Server:CountAsked("stats")).

        oApp:Monitor:LoadSessionList().
        oApp:Server:RefuseWith("sessions", "timeout", 0).
        Assert:Equals(1, oApp:Selection:Sessions:Length).
        Assert:Equals("", oApp:Monitor:ErrorMessage).
        Assert:IsFalse(oApp:Monitor:Stale).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NoticesInTheListThatTheSessionHasEnded():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().
        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0").

        oApp:Monitor:LoadSessionList().
        oApp:AnswerSessions().
        Assert:Equals(2, oApp:Server:CountAsked("stats")).
        oApp:Monitor:LoadSessionList().
        oApp:Server:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals(3, oApp:Server:CountAsked("stats")).
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):SessionId EQ ?).
    END METHOD.

    /* The refresh has to go on to the activity, and not stop after the list */
    @Test.
    METHOD PUBLIC VOID RefreshesWhileTheListIsLoading():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").

        oApp:Monitor:LoadSessionList().
        oApp:Monitor:ChooseSession(7).
        oApp:Server:AnswerFirst("sessions", "~{'sessions':[]~}").
        Assert:Equals(INT64(7), oApp:Selection:SessionId).
        oApp:AnswerSessions().
        Assert:Equals(INT64(7), oApp:Server:GetLastRequest("stats"):SessionId).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID IgnoresRepliesToEarlierRequests():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:Refresh().
        oApp:AnswerSessions().
        oApp:Server:AnswerFirst("stats", TestApp:BuildStats("a:1:0:0:0", "")).
        Assert:IsFalse(oApp:Monitor:HasData).
        oApp:AnswerStats("a:2:0:0:0").
        Assert:Equals("a 2/0/0/0/2", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID IgnoresRepliesForAnotherDatabase():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:CloseScreen().
        oApp:Connector:ChooseDatabase("stock").
        oApp:AnswerSessions().
        oApp:Monitor:Open().
        oApp:AnswerStats("old:1:0:0:0").
        Assert:IsFalse(oApp:Monitor:HasData).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheBaselineForTheSameDatabase():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:10:0:0:0").
        oApp:Monitor:ResetBaseline().
        oApp:Monitor:CloseScreen().
        oApp:Connector:ChooseDatabase("sales").
        oApp:Monitor:Open().
        oApp:AnswerSessions().
        oApp:AnswerStats("a:11:0:0:0").
        Assert:Equals("a 1/0/0/0/1", oApp:GetShown()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefreshesAtTheInterval():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:PassSeconds(60).
        Assert:Equals(1, oApp:Server:CountAsked("stats")).
        oApp:Monitor:ChooseRefreshInterval(5).
        Assert:Equals(5, oApp:Monitor:SecondsUntilRefresh).
        oApp:Monitor:PassSeconds(4).
        Assert:Equals(1, oApp:Monitor:SecondsUntilRefresh).
        Assert:Equals(1, oApp:Server:CountAsked("stats")).
        oApp:Monitor:PassSeconds(1).
        Assert:Equals(2, oApp:Server:CountAsked("stats")).
        Assert:Equals(5, oApp:Monitor:SecondsUntilRefresh).
        /* The list of sessions is not needed while all are shown. The two are from connecting and opening */
        Assert:Equals(2, oApp:Server:CountAsked("sessions")).
        /* A refresh in progress is not replaced */
        oApp:Monitor:PassSeconds(5).
        Assert:Equals(2, oApp:Server:CountAsked("stats")).
        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:JumpSeconds(12).
        Assert:Equals(3, oApp:Server:CountAsked("stats")).
        oApp:AnswerStats("a:1:0:0:0").
        oApp:Monitor:CloseScreen().
        oApp:Monitor:PassSeconds(20).
        Assert:Equals(3, oApp:Server:CountAsked("stats")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ChecksTheSessionAtEveryInterval():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:2:0:0:0").
        oApp:Monitor:ChooseRefreshInterval(3).
        oApp:Monitor:PassSeconds(3).
        oApp:Server:Answer("sessions", "~{'sessions':[]~}").
        Assert:IsTrue(oApp:Server:GetLastRequest("stats"):SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SortsByAColumn():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("b:1:9:0:0,A:2:0:0:0,c:3:0:0:0").
        Assert:Equals("b,c,A", oApp:GetNames()).
        oApp:Monitor:View:ChooseSortColumn("reads").
        oApp:Monitor:UpdateView().
        Assert:Equals("c,A,b", oApp:GetNames()).
        oApp:Monitor:View:ChooseSortColumn("reads").
        oApp:Monitor:UpdateView().
        Assert:Equals("b,A,c", oApp:GetNames()).
        oApp:Monitor:View:ChooseSortColumn("table_name").
        oApp:Monitor:UpdateView().
        Assert:Equals("A,b,c", oApp:GetNames()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsPinnedTablesOnTop():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:AnswerStats("Order:5:0:0:0,orderline:9:0:0:0,item:0:0:0:0,bin:7:0:0:0").
        oApp:Marks:TogglePin("item").
        oApp:Monitor:View:SetSearchTerm(" ORDER ").
        oApp:Monitor:HideInactive(TRUE).
        Assert:Equals("item,orderline,Order", oApp:GetNames()).
        oApp:Marks:TogglePin("item").
        oApp:Monitor:UpdateView().
        Assert:Equals("orderline,Order", oApp:GetNames()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SplitsIntoPages():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        DEFINE VARIABLE c AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 1 TO 23:
            c = c + SUBSTITUTE(",t&1:&2:0:0:0", STRING(i, "99"), 100 - i).
        END.
        oApp:Preferences:SetPageSize(10).
        oApp:AnswerStats(SUBSTRING(c, 2)).
        Assert:Equals(3, oApp:Monitor:View:PageCount).
        oApp:Monitor:View:GoToPage(9).
        oApp:Monitor:UpdateView().
        Assert:Equals(3, oApp:Monitor:View:PageNumber).
        Assert:Equals("t21,t22,t23", oApp:GetNames()).
        Assert:Equals(21, oApp:Monitor:View:FirstRow).
        Assert:Equals(23, oApp:Monitor:View:LastRow).
        oApp:Monitor:View:SetSearchTerm("t0").
        oApp:Monitor:UpdateView().
        Assert:Equals(1, oApp:Monitor:View:PageNumber).
        Assert:Equals(9, oApp:Monitor:View:RowCount).
        oApp:Monitor:View:SetSearchTerm("none").
        oApp:Monitor:UpdateView().
        Assert:Equals(0, oApp:Monitor:View:FirstRow).
        Assert:Equals(0, oApp:Monitor:View:LastRow).
        Assert:Equals(1, oApp:Monitor:View:PageCount).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysWhatIsMissing():
        oApp = NEW TestApp().
        oApp:Monitor:Refresh().
        Assert:Equals("Select a server and database before loading monitor data.", oApp:Monitor:ErrorMessage).
        Assert:IsFalse(oApp:Monitor:Loading).
    END METHOD.

END CLASS.
