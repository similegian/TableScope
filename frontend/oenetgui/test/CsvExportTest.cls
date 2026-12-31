USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS CsvExportTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID ContainsTheRowsAsShown():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Marks:SaveRule("reads", "warning", 5).
        oApp:Marks:SaveRule("reads", "critical", 9).
        oApp:Marks:TogglePin("low").
        oApp:AnswerStats("high:9:1:0:0,mid:5:0:0:0,low:1:0:0:0,none:0:0:0:0:x").
        Assert:Equals("Table,Reads,Creates,Updates,Deletes,Total,Threshold" + CHR(10) + "low,1,0,0,0,1,None" + CHR(10)
            + "high,9,1,0,0,10,Critical" + CHR(10) + "mid,5,0,0,0,5,Warning" + CHR(10) + "none,,,,,,None", STRING(oApp:Monitor:BuildCsv())).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ContainsTheRowsOfAllPages():
        DEFINE VARIABLE cTables AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cCsv    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().
        oApp:Preferences:SetPageSize(10).
        DO i = 1 TO 12:
            cTables = cTables + (IF i EQ 1 THEN "" ELSE ",") + SUBSTITUTE("t&1:&2:0:0:0", i, 100 - i).
        END.
        oApp:AnswerStats(cTables).
        oApp:Monitor:View:GoToPage(2).
        oApp:Monitor:UpdateView().
        Assert:Equals("t11,t12", oApp:GetNames()).
        cCsv = STRING(oApp:Monitor:BuildCsv()).
        Assert:Equals(13, NUM-ENTRIES(cCsv, CHR(10))).
        Assert:Equals("t1,99,0,0,0,99,None", ENTRY(2, cCsv, CHR(10))).
        Assert:Equals("t12,88,0,0,0,88,None", ENTRY(13, cCsv, CHR(10))).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID MakesNamesSafe():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:AnswerSessions().

        oApp:Server:Answer("stats", "~{'timestamp':'T','tables':[~{'table_name':'=1+1','reads':3,'creates':0,'updates':0,'deletes':0~},~{'table_name':'a,b','reads':2,'creates':0,'updates':0,'deletes':0~}]~}").
        Assert:Equals("'=1+1,3,0,0,0,3,None", ENTRY(2, STRING(oApp:Monitor:BuildCsv()), CHR(10))).
        Assert:Equals('"a,b",2,0,0,0,2,None', ENTRY(3, STRING(oApp:Monitor:BuildCsv()), CHR(10))).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NamesTheFileAfterWhatIsShown():
        oApp = NEW TestApp().
        oApp:OpenMonitor().
        oApp:Monitor:ChooseSession(7).
        oApp:AnswerSessions().
        oApp:AnswerStats("a:1:0:0:0").
        Assert:Equals("tablescope_alpha_sales_since_reset_session-7_2024-03-01t14-22-00z.csv", oApp:Monitor:BuildExportName()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID NamesTheFileAfterItsContents():
        Assert:Equals("tablescope_my-server-1_sales_since_reset_all-sessions_2024-03-01t14-22-00z.csv",
            CsvExport:BuildFileName(" My Server (1) ", "sales", "since_reset", ?, "2024-03-01T14:22:00Z", FALSE)).
        Assert:Equals("tablescope_unknown_sales_since_reset_session-7_t_STALE.csv",
            CsvExport:BuildFileName("..", "sales", "since_reset", 7, "T", TRUE)).
    END METHOD.

END CLASS.
