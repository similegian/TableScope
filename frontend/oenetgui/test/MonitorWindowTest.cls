/* Uses the controls of the monitor screen, with a fake server */

USING OpenEdge.Core.Assert.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.Formatter.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS MonitorWindowTest:

    DEFINE PRIVATE VARIABLE cFile   AS CHARACTER    NO-UNDO.
    DEFINE PRIVATE VARIABLE oServer AS FakeServer   NO-UNDO.
    DEFINE PRIVATE VARIABLE oApp    AS App          NO-UNDO.
    DEFINE PRIVATE VARIABLE oForm   AS MainForm     NO-UNDO.
    DEFINE PRIVATE VARIABLE oGrid   AS DataGridView NO-UNDO.
    DEFINE PRIVATE VARIABLE cDialog AS CHARACTER    NO-UNDO.
    DEFINE PRIVATE VARIABLE iResized AS INTEGER     NO-UNDO.

    /* On the monitor screen, with the sessions but without data */
    @Setup.
    METHOD PUBLIC VOID SetUp():
        ASSIGN
            cFile   = SESSION:TEMP-DIRECTORY + "tablescope-test-" + GUID + ".json"
            oServer = NEW FakeServer()
            oApp    = NEW App(cFile, oServer).
        oApp:Servers:AddServer("alpha", "http://alpha:3001", "").
        oForm = NEW MainForm(oApp).
        oForm:Show().
        /* The narrow layout has tests of its own */
        oForm:Width = 900.
        oApp:Connector:ConnectServer(oApp:Servers:GetList():GetJsonObject(1):GetCharacter("id")).
        oServer:Answer("health", "~{'version':'1'~}").
        oServer:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales'~}]~}").
        AnswerSessions().
        AnswerSessions().
        oGrid = CAST(oForm:Controls:Find("tables", TRUE):GetValue(0), DataGridView).
    END METHOD.

    @TearDown.
    METHOD PUBLIC VOID CleanUp():
        oForm:Dispose().
        OS-DELETE VALUE(cFile).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID DoesNothingAfterClosing():
        oApp:Monitor:Refresh().
        oForm:Dispose().
        oServer:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals(1, oServer:CountAsked("stats")).
        AnswerStats("customer:1:0:0:0").
        Assert:IsFalse(oApp:Monitor:HasData).
    END METHOD.

    /* Without it, the rows appear one by one in a slow session */
    @Test.
    METHOD PUBLIC VOID ShowsAllRowsAtOnce():
        Assert:IsTrue(LOGICAL(UNBOX(oGrid:GetType():GetProperty("DoubleBuffered",
            CAST(Progress.Util.EnumHelper:Or(System.Reflection.BindingFlags:Instance, System.Reflection.BindingFlags:NonPublic),
                System.Reflection.BindingFlags)):GetValue(oGrid)))).
    END METHOD.

    /* Only the dark theme draws them itself */
    @Test.
    METHOD PUBLIC VOID DrawsTickBoxesForTheTheme():
        DEFINE VARIABLE cLight AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cDark  AS CHARACTER NO-UNDO.
        AnswerStats("customer:1:0:0:0").
        cLight = GetBoxColor().
        Windows:PressIn(oForm, "theme").
        cDark = GetBoxColor().
        Windows:PressIn(oForm, "theme").
        Assert:NotEqual(cLight, cDark).
        Assert:Equals(cLight, GetBoxColor()).
    END METHOD.

    /* In the middle of the empty tick box in the first row */
    METHOD PRIVATE CHARACTER GetBoxColor():
        DEFINE VARIABLE oPicture AS System.Drawing.Bitmap    NO-UNDO.
        DEFINE VARIABLE oCell    AS System.Drawing.Rectangle NO-UNDO.
        oPicture = NEW System.Drawing.Bitmap(oGrid:Width, oGrid:Height).
        oGrid:DrawToBitmap(oPicture, NEW System.Drawing.Rectangle(0, 0, oGrid:Width, oGrid:Height)).
        oCell = oGrid:GetCellDisplayRectangle(0, 0, FALSE).
        RETURN oPicture:GetPixel(oCell:X + INTEGER(TRUNCATE(oCell:Width / 2, 0)), oCell:Y + INTEGER(TRUNCATE(oCell:Height / 2, 0))):ToString().
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsTheActivity():
        Assert:Equals("...", GetText("total-reads")).
        Assert:IsFalse(Windows:FindControl(oForm, "export"):Enabled).
        Assert:IsTrue(GetText("status") BEGINS "Loading table activity").
        AnswerStats("customer:1200:3:0:0,archive:0:0:0:0:x,item:5:0:0:0").
        Assert:Equals("customer|" + Formatter:FormatCell(1200) + "|3|-|-|" + Formatter:FormatCell(1203), GetRow(0)).
        Assert:Equals("item|5|-|-|-|5", GetRow(1)).
        Assert:Equals("archive|||||not counted", GetRow(2)).
        Assert:Equals(Formatter:FormatSummary(1205), GetText("total-reads")).
        Assert:Equals("Showing 1-3 of 3 tables", GetText("footer")).
        Assert:IsTrue(Windows:FindControl(oForm, "export"):Enabled).
        Assert:IsTrue(GetText("status") BEGINS "Last updated").
        Assert:IsTrue(Windows:ShowsText(oForm, "The database does not count the activity of 1 of 3 tables. In OpenEdge, -tablerangesize sets how many it counts.")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsScreenReadersAboutRefreshes():
        AnswerStats("a:9:0:0:0,b:0:0:0:0:x").
        Assert:IsTrue(Announcer:LastText BEGINS "Last updated ").
        Windows:PressIn(oForm, "refresh").
        Assert:Equals("Loading table activity", Announcer:LastText).
        AnswerSessions().
        oServer:RefuseWith("stats", "timeout", 0).
        Assert:Equals("Could not refresh table activity data. The server did not answer in time.", Announcer:LastText).
        /* Not about every automatic one, but still when it fails */
        Choose("intervals", "Every 5 seconds").
        Announcer:LastText = "".
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats("a:10:0:0:0").
        Assert:Equals("", Announcer:LastText).
        oApp:Monitor:Refresh().
        AnswerSessions().
        oServer:RefuseWith("stats", "http", 500).
        Assert:IsTrue(Announcer:LastText BEGINS "Could not refresh table activity data.").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StartsInTheFilter():
        Assert:Equals("search", GetFocused()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ClearsTheFilter():
        AnswerStats("order:9:0:0:0,item:5:0:0:0").
        Assert:IsFalse(IsVisible("clear-search")).
        Windows:FindControl(oForm, "search"):Text = "ite".
        Assert:Equals(1, oGrid:RowCount).
        Assert:IsTrue(IsVisible("clear-search")).
        /* Beside the text, not over it */
        Assert:IsTrue(Windows:FindControl(oForm, "search"):Right LE Windows:FindControl(oForm, "clear-search"):Left).
        Assert:IsTrue(Windows:FindControl(oForm, "clear-search"):Bottom LE Windows:FindControl(oForm, "clear-search"):Parent:ClientSize:Height).
        /* A click gives it the focus */
        Windows:FindControl(oForm, "clear-search"):Select().
        Windows:PressIn(oForm, "clear-search").
        Assert:Equals("", GetText("search")).
        Assert:Equals(2, oGrid:RowCount).
        Assert:IsFalse(IsVisible("clear-search")).
        Assert:Equals("search", GetFocused()).
    END METHOD.

    METHOD PRIVATE CHARACTER GetFocused():
        DEFINE VARIABLE oFocused AS Control NO-UNDO.
        /* The innermost one */
        oFocused = oForm:ActiveControl.
        DO WHILE TYPE-OF(oFocused, ContainerControl) AND VALID-OBJECT(CAST(oFocused, ContainerControl):ActiveControl):
            oFocused = CAST(oFocused, ContainerControl):ActiveControl.
        END.
        RETURN oFocused:Name.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsOnlyTheErrorIfTheFirstLoadFails():
        oServer:RefuseWith("stats", "http", 500).
        Assert:IsTrue(Windows:ShowsText(oForm, "Could not refresh table activity data. The server answered with an error (500).")).
        Assert:IsFalse(oGrid:Visible).
        Assert:IsFalse(Windows:ShowsText(oForm, "...")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID MarksOldDataAsStale():
        AnswerStats("a:1:0:0:0").
        Windows:PressIn(oForm, "refresh").
        AnswerSessions().
        oServer:RefuseWith("stats", "timeout", 0).
        Assert:IsTrue(Windows:ShowsText(oForm, "alpha (stale) - Sales")).
        Assert:IsTrue(Windows:ShowsText(oForm, "Data is stale. Last successful refresh: " + Formatter:FormatTimestamp("2024-03-01T14:22:00Z"))).
        Assert:Equals("a|1|-|-|-|1", GetRow(0)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ComparesFiltersAndHides():
        AnswerStats("order:9:0:0:0,item:5:0:0:0").
        Windows:PressIn(oForm, "reset").
        Assert:Equals("item|-|-|-|-|-", GetRow(0)).
        Choose("windows", "Since Database Start").
        Assert:Equals("order|9|-|-|-|9", GetRow(0)).
        Windows:FindControl(oForm, "search"):Text = "ITE".
        Assert:Equals(1, oGrid:RowCount).
        Windows:FindControl(oForm, "search"):Text = "none".
        Assert:IsTrue(Windows:ShowsText(oForm, "No tables match. Change the filter or turn off Hide inactive to see more tables.")).
        Windows:FindControl(oForm, "search"):Text = "".
        /* This window turns Hide inactive on */
        Choose("windows", "Since Last Refresh").
        Assert:IsTrue(CAST(Windows:FindControl(oForm, "hide-inactive"), CheckBox):Checked).
        CAST(Windows:FindControl(oForm, "hide-inactive"), CheckBox):Checked = FALSE.
        Assert:IsFalse(oApp:Preferences:HideInactive).
    END METHOD.

    /* As after a start while the server cannot list its sessions */
    @Test.
    METHOD PUBLIC VOID LeavesASessionThatItCannotCheck():
        DEFINE VARIABLE oList AS ComboBox NO-UNDO.
        oApp:Monitor:ChooseSession(7).
        AnswerSessions().
        oForm:Dispose().
        ASSIGN
            oServer = NEW FakeServer()
            oApp    = NEW App(cFile, oServer)
            oForm   = NEW MainForm(oApp).
        oForm:Show().
        /* The window does this itself, but only in the message loop */
        oApp:Connector:Start(FALSE).
        oServer:Answer("health", "~{'version':'1'~}").
        oServer:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales'~}]~}").
        oServer:RefuseWith("sessions", "http", 500).
        oServer:RefuseWith("sessions", "http", 500).
        oList = CAST(Windows:FindControl(oForm, "sessions"), ComboBox).
        Assert:Equals("7 - not checked", oList:Text).
        Choose("sessions", "All sessions").
        oServer:RefuseWith("sessions", "http", 500).
        Assert:IsTrue(oServer:GetLastRequest("stats"):SessionId EQ ?).
        Assert:Equals("All sessions", oList:Text).
        Assert:Equals(1, oList:Items:Count).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsOneSession():
        AnswerStats("a:9:0:0:0").
        Choose("sessions", "7 - anna").
        AnswerSessions().
        Assert:Equals(INT64(7), oServer:GetLastRequest("stats"):SessionId).
        /* It ends */
        AnswerStats("a:1:0:0:0").
        Windows:PressIn(oForm, "refresh").
        oServer:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals("All sessions", GetText("sessions")).
        Assert:IsTrue(oServer:GetLastRequest("stats"):SessionId EQ ?).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID MarksThresholdsWithTextToo():
        oApp:Marks:SaveRule("reads", "warning", 5).
        oApp:Marks:SaveRule("reads", "critical", 9).
        AnswerStats("a:9:0:0:0,b:5:0:0:0,c:1:0:0:0").
        Assert:Equals("a|9  CRIT|-|-|-|9", GetRow(0)).
        Assert:Equals("b|5  WARN|-|-|-|5", GetRow(1)).
        Assert:Equals("Showing 1-3 of 3 tables     1 warning, 1 critical", GetText("footer")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SortsAndPinsWithTheKeyboard():
        AnswerStats("a:1:9:0:0,b:5:0:0:0").
        oGrid:CurrentCell = oGrid:Rows[1]:Cells[2].
        RaiseKey(Keys:F3).
        Assert:Equals("b|5|-|-|-|5", GetRow(0)).
        Assert:Equals("7531", FindArrow(2)).
        RaiseKey(Keys:F3).
        Assert:Equals("a|1|9|-|-|10", GetRow(0)).
        /* The second row is b */
        oGrid:CurrentCell = oGrid:Rows[1]:Cells[1].
        RaiseKey(Keys:Space).
        Assert:IsTrue(oApp:Marks:IsPinned("b")).
        Assert:Equals("b|5|-|-|-|5", GetRow(0)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TurnsPages():
        DEFINE VARIABLE cTables AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        DO i = 1 TO 23:
            cTables = cTables + SUBSTITUTE(",t&1:&2:0:0:0", STRING(i, "99"), 100 - i).
        END.
        AnswerStats(SUBSTRING(cTables, 2)).
        Assert:IsFalse(Windows:FindControl(oForm, "page-3"):Enabled).
        Choose("page-sizes", "10").
        Assert:Equals(10, oGrid:RowCount).
        Assert:IsFalse(Windows:FindControl(oForm, "page-1"):Enabled).
        Windows:PressIn(oForm, "page-3").
        Assert:Equals("2 / 3", GetText("page")).
        Windows:PressIn(oForm, "page-4").
        Assert:Equals(3, oGrid:RowCount).
        Assert:Equals("Showing 21-23 of 23 tables", GetText("footer")).
        Windows:PressIn(oForm, "page-2").
        Windows:PressIn(oForm, "page-1").
        Assert:Equals("1 / 3", GetText("page")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysWhenTheNextRefreshComes():
        DEFINE VARIABLE dtStart AS DATETIME NO-UNDO.
        AnswerStats("a:1:0:0:0").
        dtStart = StartCountdown().
        Assert:Equals(2, oServer:CountAsked("stats")).
        oApp:Monitor:Tick(ADD-INTERVAL(dtStart, 3, "seconds")).
        Assert:IsTrue(GetText("status") MATCHES "*Auto-refresh every 5s, next in 2s").
        Assert:Equals(2, oServer:CountAsked("stats")).
        oApp:Monitor:Tick(ADD-INTERVAL(dtStart, 6, "seconds")).
        Assert:Equals(3, oServer:CountAsked("stats")).
        /* Not on another screen */
        Windows:PressIn(oForm, "servers").
        AnswerStats("a:1:0:0:0").
        oApp:Monitor:Tick(ADD-INTERVAL(dtStart, 60, "seconds")).
        Assert:Equals(3, oServer:CountAsked("stats")).
    END METHOD.

    /* Refreshes every 5 seconds from the returned time. An automatic refresh counts from the time of its tick, and not from
       the real one, so it does not matter how slow the test is */
    METHOD PRIVATE DATETIME StartCountdown():
        DEFINE VARIABLE dtStart AS DATETIME NO-UNDO.
        Choose("intervals", "Every 5 seconds").
        dtStart = ADD-INTERVAL(NOW, 1, "minutes").
        oApp:Monitor:Tick(dtStart).
        AnswerStats("a:1:0:0:0").
        RETURN dtStart.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID FitsBesideAnotherApp():
        oApp:Marks:SaveRule("reads", "warning", 5).
        oApp:Marks:SaveRule("reads", "critical", 9).
        AnswerStats("a:9:0:0:0,b:5:0:0:0,c:0:0:0:0:x").
        oForm:Width = 460.
        Assert:Equals("a|!9|-|-|-|9", GetRow(0)).
        Assert:Equals("b|*5|-|-|-|5", GetRow(1)).
        Assert:Equals("c|||||n/a", GetRow(2)).
        Assert:Equals("1-3 of 3" + CHR(10) + "1 warn, 1 crit", GetText("footer")).
        Assert:IsTrue(Windows:ShowsText(oForm, "Sales (connected)")).
        /* A number that is cut off could be misread */
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats("a:1248012:99999:0:0").
        Assert:Equals("a|!" + Formatter:FormatSummary(1248012) + "|" + Formatter:FormatCell(99999) + "|-|-|" + Formatter:FormatSummary(1348011), GetRow(0)).
        Assert:Equals(Formatter:FormatCell(1248012) + " critical", oGrid:Rows[0]:Cells[2]:ToolTipText).
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats("a:9:0:0:0").
        /* The rest is behind a button */
        Assert:IsFalse(IsVisible("windows")).
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = TRUE.
        Assert:IsTrue(IsVisible("windows")).
        CAST(Windows:FindControl(oForm, "keep-on-top"), CheckBox):Checked = TRUE.
        Assert:IsTrue(oForm:TopMost).
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = FALSE.
        /* All of it is back in a wide window */
        oForm:Width = 900.
        Assert:IsTrue(IsVisible("windows")).
        Assert:IsFalse(IsVisible("options")).
        Assert:Equals("a|9  CRIT|-|-|-|9", GetRow(0)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ChangesThresholdRules():
        DEFINE VARIABLE oDialog AS ThresholdDialog NO-UNDO.
        AnswerStats("a:9:0:0:0,b:5:0:0:0").
        oDialog = NEW ThresholdDialog(oApp, NEW Theme(oApp:Preferences)).
        oDialog:Show().
        Assert:IsTrue(Windows:ShowsText(oDialog, "No rules for this database yet.")).
        Windows:FindControl(oDialog, "limit"):Text = "0".
        Windows:PressIn(oDialog, "save").
        Assert:IsTrue(Windows:ShowsText(oDialog, "Enter a positive whole number as the limit.")).
        ChooseIn(oDialog, "metric", "Reads").
        Windows:FindControl(oDialog, "limit"):Text = "5".
        Windows:PressIn(oDialog, "save").
        Assert:IsFalse(Windows:ShowsText(oDialog, "Enter a positive whole number as the limit.")).
        Assert:IsTrue(Windows:ShowsText(oDialog, "Reads from 5: warning")).
        /* The table shows it at once */
        Assert:Equals("b|5  WARN|-|-|-|5", GetRow(1)).
        /* A rule that gets another severity replaces the old one */
        Windows:PressIn(oDialog, "edit|reads|warning").
        Assert:Equals("5", Windows:FindControl(oDialog, "limit"):Text).
        ChooseIn(oDialog, "severity", "Critical").
        Windows:PressIn(oDialog, "save").
        Assert:Equals(1, oApp:Marks:GetRules():Length).
        Assert:Equals("b|5  CRIT|-|-|-|5", GetRow(1)).
        Windows:PressIn(oDialog, "delete|reads|critical").
        Assert:Equals("b|5|-|-|-|5", GetRow(1)).
        Assert:Equals("", Windows:FindCutOff(oDialog)).
        oDialog:Dispose().
    END METHOD.

    @Test.
    METHOD PUBLIC VOID OpensTheRealThresholdDialog():
        DEFINE VARIABLE oTimer AS Timer NO-UNDO.
        Windows:AllowDialogs().
        oTimer = NEW Timer().
        oTimer:Interval = 300.
        oTimer:Tick:Subscribe(CloseDialog).
        oTimer:Start().
        Windows:PressIn(oForm, "thresholds").
        oTimer:Dispose().
        Assert:Equals("Threshold rules", cDialog).
    END METHOD.

    METHOD PRIVATE VOID CloseDialog ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        CAST(poSender, Timer):Stop().
        cDialog = Application:OpenForms[Application:OpenForms:Count - 1]:Text.
        Windows:PressIn(Application:OpenForms[Application:OpenForms:Count - 1], "close").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID HasButtonsOfTheSameHeight():
        DEFINE VARIABLE cNames AS CHARACTER NO-UNDO INITIAL "reset,export,options".
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        oForm:Width = 420.
        DO i = 1 TO NUM-ENTRIES(cNames):
            Assert:Equals(Windows:FindControl(oForm, "refresh"):Height, Windows:FindControl(oForm, ENTRY(i, cNames)):Height).
            /* A text that does not fit would continue on a second line, out of sight */
            Assert:IsTrue(TextRenderer:MeasureText(Windows:FindControl(oForm, "reset"):Text, Windows:FindControl(oForm, "reset"):Font):Width LT Windows:FindControl(oForm, "reset"):Width - 6).
            Assert:Equals(Windows:FindControl(oForm, "refresh"):Top, Windows:FindControl(oForm, ENTRY(i, cNames)):Top).
        END.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LinesUpTheControlsInTheBar():
        DEFINE VARIABLE cNames  AS CHARACTER NO-UNDO INITIAL "refresh,reset,export,options".
        DEFINE VARIABLE cFooter AS CHARACTER NO-UNDO INITIAL "page-sizes-label,page-sizes,page-2,page-3,page-4,page,footer".
        DEFINE VARIABLE cPlace  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iTheme  AS INTEGER   NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        AnswerStats("a:9:0:0:0").
        oForm:Width = 420.
        Assert:IsTrue(HaveSameMiddle("sessions", "search-label")).
        DO i = 1 TO NUM-ENTRIES(cFooter):
            Assert:IsTrue(HaveSameMiddle("page-1", ENTRY(i, cFooter)), ENTRY(i, cFooter)).
            /* The text has to be in the middle too */
            IF TYPE-OF(Windows:FindControl(oForm, ENTRY(i, cFooter)), Label) THEN
                Assert:Equals("MiddleLeft", CAST(Windows:FindControl(oForm, ENTRY(i, cFooter)), Label):TextAlign:ToString()).
        END.
        Assert:Equals(Windows:FindControl(oForm, "page-sizes"):Height, Windows:FindControl(oForm, "page-1"):Height).
        DO iTheme = 1 TO 2:
            cPlace = DescribeHeight(Windows:FindControl(oForm, "sessions")).
            /* The field with the button in it */
            Assert:Equals(cPlace, DescribeHeight(Windows:FindControl(oForm, "search"):Parent)).
            DO i = 1 TO NUM-ENTRIES(cNames):
                Assert:Equals(cPlace, DescribeHeight(Windows:FindControl(oForm, ENTRY(i, cNames)))).
            END.
            Windows:PressIn(oForm, "theme").
        END.
        /* The options are in two rows in a narrow window */
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = TRUE.
        Assert:IsTrue(HaveSameMiddle("keep-on-top", "thresholds")).
        oForm:Width = 900.
        Assert:IsTrue(HaveSameMiddle("windows", "hide-inactive")).
        Assert:IsTrue(HaveSameMiddle("keep-on-top", "thresholds")).
        Assert:Equals(DescribeHeight(Windows:FindControl(oForm, "windows")), DescribeHeight(Windows:FindControl(oForm, "thresholds"))).
    END METHOD.

    /* On screen, to the nearest pixel, because one height can be odd and the other even */
    METHOD PRIVATE LOGICAL HaveSameMiddle ( INPUT pcName AS CHARACTER, INPUT pcOther AS CHARACTER ):
        RETURN ABSOLUTE(GetTwiceMiddle(pcName) - GetTwiceMiddle(pcOther)) LE 2.
    END METHOD.

    METHOD PRIVATE INTEGER GetTwiceMiddle ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oControl AS Control                  NO-UNDO.
        DEFINE VARIABLE oPlace   AS System.Drawing.Rectangle NO-UNDO.
        ASSIGN
            oControl = Windows:FindControl(oForm, pcName)
            oPlace   = oControl:Parent:RectangleToScreen(oControl:Bounds).
        RETURN oPlace:Top + oPlace:Bottom.
    END METHOD.

    /* With its border */
    METHOD PRIVATE CHARACTER DescribeHeight ( INPUT poControl AS Control ):
        RETURN SUBSTITUTE("top &1, height &2", poControl:Parent:RectangleToScreen(poControl:Bounds):Y, poControl:Height).
    END METHOD.

    /* The app writes the text of disabled ones itself */
    @Test.
    METHOD PUBLIC VOID KeepsTheTextOfDisabledButtonsInPlace():
        DEFINE VARIABLE cNames  AS CHARACTER NO-UNDO INITIAL "page-1,page-2,page-3,page-4,export".
        DEFINE VARIABLE cPlace  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE oButton AS Button    NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        AnswerStats("a:9:0:0:0").
        DO i = 1 TO NUM-ENTRIES(cNames):
            ASSIGN
                oButton         = CAST(Windows:FindControl(oForm, ENTRY(i, cNames)), Button)
                oButton:Enabled = TRUE
                cPlace          = FindInk(oButton)
                oButton:Enabled = FALSE.
            Assert:Equals(ENTRY(i, cNames) + cPlace, ENTRY(i, cNames) + FindInk(oButton)).
        END.
    END METHOD.

    /* Where the text is, in pixels inside the border */
    METHOD PRIVATE CHARACTER FindInk ( INPUT poButton AS Button ):
        DEFINE VARIABLE oPicture AS System.Drawing.Bitmap NO-UNDO.
        DEFINE VARIABLE iBack    AS INTEGER NO-UNDO.
        DEFINE VARIABLE iLeft    AS INTEGER NO-UNDO INITIAL 999.
        DEFINE VARIABLE iRight   AS INTEGER NO-UNDO.
        DEFINE VARIABLE iTop     AS INTEGER NO-UNDO INITIAL 999.
        DEFINE VARIABLE iBottom  AS INTEGER NO-UNDO.
        DEFINE VARIABLE iX       AS INTEGER NO-UNDO.
        DEFINE VARIABLE iY       AS INTEGER NO-UNDO.
        oPicture = NEW System.Drawing.Bitmap(poButton:Width, poButton:Height).
        poButton:DrawToBitmap(oPicture, NEW System.Drawing.Rectangle(0, 0, poButton:Width, poButton:Height)).
        iBack = oPicture:GetPixel(3, 3):ToArgb().
        DO iY = 3 TO poButton:Height - 4:
            DO iX = 3 TO poButton:Width - 4:
                IF oPicture:GetPixel(iX, iY):ToArgb() NE iBack THEN
                    ASSIGN
                        iLeft   = MINIMUM(iLeft, iX)
                        iRight  = MAXIMUM(iRight, iX)
                        iTop    = MINIMUM(iTop, iY)
                        iBottom = MAXIMUM(iBottom, iY).
            END.
        END.
        oPicture:Dispose().
        RETURN SUBSTITUTE(" from &1,&2 to &3,&4", iLeft, iTop, iRight, iBottom).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsOnlyTheTable():
        AnswerStats("a:9:0:0:0,b:0:0:0:0:x").
        Windows:PressIn(oForm, "table-only").
        Assert:IsFalse(IsVisible("servers")).
        Assert:IsFalse(IsVisible("theme")).
        Assert:IsFalse(IsVisible("search")).
        Assert:IsFalse(IsVisible("total-reads")).
        Assert:IsFalse(IsVisible("footer")).
        Assert:IsTrue(oGrid:Visible).
        Assert:IsTrue(GetText("slim") BEGINS "Sales   ").
        oApp:Monitor:HideInactive(TRUE).
        Assert:IsTrue(GetText("slim") BEGINS "Sales, filtered   ").
        oApp:Monitor:HideInactive(FALSE).
        oApp:Monitor:View:SetSearchTerm("a").
        oApp:Monitor:ChooseSession(7).
        AnswerSessions().
        AnswerStats("a:9:0:0:0").
        Assert:IsTrue(GetText("slim") BEGINS "Sales, session 7, filtered   ").
        Windows:PressIn(oForm, "slim-reset").
        Assert:Equals("a|-|-|-|-|-", GetRow(0)).
        Windows:PressIn(oForm, "slim-refresh").
        AnswerSessions().
        AnswerStats("a:12:0:0:0").
        Assert:Equals("a|3|-|-|-|3", GetRow(0)).
        /* What makes the numbers wrong is still shown */
        oApp:Monitor:Refresh().
        AnswerSessions().
        oServer:RefuseWith("stats", "timeout", 0).
        Assert:IsTrue(Windows:ShowsText(oForm, "Could not refresh table activity data. The server did not answer in time.")).
        Windows:PressIn(oForm, "show-all").
        Assert:IsTrue(IsVisible("servers")).
        Assert:IsTrue(IsVisible("total-reads")).
        Assert:IsFalse(IsVisible("slim")).
        /* With the keyboard, and the other screens keep their tabs */
        RaiseKeyIn(oForm, Keys:F11).
        Assert:IsTrue(IsVisible("slim")).
        oApp:Connector:ShowServers().
        Assert:IsTrue(IsVisible("servers")).
        oApp:Connector:ShowMonitor().
        Assert:IsFalse(IsVisible("servers")).
        RaiseKeyIn(oForm, Keys:Escape).
        Assert:IsTrue(IsVisible("servers")).
        Assert:IsFalse(oApp:Preferences:TableOnly).
    END METHOD.

    /* .NET made it small and large again for every new text. It was gone in between, for as long as a refresh took */
    @Test.
    METHOD PUBLIC VOID KeepsTheSizeOfTheTextAboveTheTableOnly():
        DEFINE VARIABLE oSlim AS Control NO-UNDO.
        AnswerStats("a:9:0:0:0").
        Windows:PressIn(oForm, "table-only").
        ASSIGN
            oSlim    = Windows:FindControl(oForm, "slim")
            iResized = 0.
        oSlim:Resize:Subscribe(OnResized).
        oApp:Monitor:HideInactive(TRUE).
        Assert:IsTrue(oSlim:Text BEGINS "Sales, filtered   ").
        Assert:Equals(0, iResized).
        /* It still follows the window */
        oForm:Width = oForm:Width + 50.
        Assert:IsTrue(iResized GT 0).
        Assert:Equals("", Windows:FindCutOff(oForm)).
    END METHOD.

    METHOD PRIVATE VOID OnResized ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        iResized = iResized + 1.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StartsTheCountdownAgainAfterARefresh():
        DEFINE VARIABLE dtStart AS DATETIME NO-UNDO.
        AnswerStats("a:9:0:0:0").
        dtStart = StartCountdown().
        oForm:Width = 460.
        oApp:Monitor:Tick(ADD-INTERVAL(dtStart, 3, "seconds")).
        Assert:IsTrue(GetText("status") MATCHES "*next in 2s").
        Windows:PressIn(oForm, "refresh").
        AnswerSessions().
        AnswerStats("a:9:0:0:0").
        Assert:IsTrue(GetText("status") MATCHES "*next in 5s").
    END METHOD.

    /* The countdown updates the screen every second */
    @Test.
    METHOD PUBLIC VOID LeavesTheItemUnderTheMouseInAnOpenList():
        DEFINE VARIABLE oList  AS ComboBox  NO-UNDO.
        DEFINE VARIABLE cLists AS CHARACTER NO-UNDO INITIAL "sessions,windows,intervals,page-sizes".
        DEFINE VARIABLE dtNow  AS DATETIME  NO-UNDO.
        DEFINE VARIABLE iItem  AS INTEGER   NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        AnswerStats("a:9:0:0:0").
        Choose("intervals", "Every 5 seconds").
        dtNow = NOW.
        DO i = 1 TO NUM-ENTRIES(cLists):
            ASSIGN
                oList             = CAST(Windows:FindControl(oForm, ENTRY(i, cLists)), ComboBox)
                iItem             = oList:SelectedIndex
                oList:DroppedDown = TRUE.
            Assert:IsTrue(oList:DroppedDown).
            RUN hover-item.p (oList:Handle:ToInt64(), (IF iItem EQ 0 THEN 1 ELSE 0)).
            oApp:Monitor:Tick(ADD-INTERVAL(dtNow, 1, "seconds")).
            Assert:Equals((IF iItem EQ 0 THEN 1 ELSE 0), oList:SelectedIndex).
            /* Closed without a choice */
            oList:DroppedDown = FALSE.
            oApp:Monitor:Tick(ADD-INTERVAL(dtNow, 1, "seconds")).
            Assert:Equals(iItem, oList:SelectedIndex).
        END.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID CountsCriticalTablesInTheTitle():
        oApp:Marks:SaveRule("reads", "critical", 9).
        AnswerStats("a:9:0:0:0,b:5:0:0:0").
        Assert:IsTrue(oForm:Text BEGINS "(1) TableScope").
        Assert:Equals("Showing 1-2 of 2 tables     1 critical", GetText("footer")).
        Windows:PressIn(oForm, "reset").
        Assert:IsTrue(oForm:Text BEGINS "TableScope").
        /* Nothing is marked, so nothing is said */
        Assert:Equals("Showing 1-2 of 2 tables", GetText("footer")).
        oApp:Monitor:ChooseWindow("since_database_start").
        Assert:IsTrue(oForm:Text BEGINS "(1) TableScope").
        Windows:PressIn(oForm, "servers").
        Assert:IsTrue(oForm:Text BEGINS "TableScope").
    END METHOD.

    /* So that a second click undoes the first, without moving the mouse */
    @Test.
    METHOD PUBLIC VOID MaximizesAndReturnsInTheSamePlace():
        DEFINE VARIABLE oPlace AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE oMouse AS System.Drawing.Point     NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER                  NO-UNDO.
        AnswerStats("a:9:0:0:0").
        DO i = 1 TO 2:
            oForm:Width = (IF i EQ 1 THEN 420 ELSE 900).
            oPlace = Windows:GetPlace(oForm, "table-only").
            oMouse = NEW System.Drawing.Point(oPlace:X + 16, oPlace:Y + 14).
            Windows:PressIn(oForm, "table-only").
            oPlace = Windows:GetPlace(oForm, "show-all").
            Assert:IsTrue(oPlace:Contains(oMouse)).
            /* Not only just */
            Assert:IsTrue(ABSOLUTE(oPlace:X + 16 - oMouse:X) LE 2 AND ABSOLUTE(oPlace:Y + 14 - oMouse:Y) LE 2).
            Windows:PressIn(oForm, "show-all").
            Assert:IsTrue(Windows:GetPlace(oForm, "table-only"):Contains(oMouse)).
        END.
        Windows:PressIn(oForm, "servers").
        Assert:IsFalse(IsVisible("table-only")).
    END METHOD.

    /* .NET puts a control that is shown for the first time in front of the others, which changed their order on screen */
    @Test.
    METHOD PUBLIC VOID KeepsTheOrderAfterAStartWithTheTableOnly():
        oForm:Dispose().
        oApp:Preferences:SetTableOnly(TRUE).
        oApp:Connector:ShowServers().
        oForm = NEW MainForm(oApp).
        oForm:Show().
        oApp:Connector:ShowMonitor().
        AnswerSessions().
        AnswerStats("a:9:0:0:0,b:0:0:0:0:x").
        Windows:PressIn(oForm, "show-all").
        oApp:Monitor:Refresh().
        AnswerSessions().
        oServer:RefuseWith("stats", "timeout", 0).
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = TRUE.
        Assert:Equals("", FindWrongOrder("theme,servers,search,windows,status,total-reads,tables,footer")).
    END METHOD.

    /* From top to bottom */
    METHOD PRIVATE CHARACTER FindWrongOrder ( INPUT pcNames AS CHARACTER ):
        DEFINE VARIABLE iTop  AS INTEGER NO-UNDO INITIAL ?.
        DEFINE VARIABLE iLast AS INTEGER NO-UNDO INITIAL -1.
        DEFINE VARIABLE i     AS INTEGER NO-UNDO.
        DO i = 1 TO NUM-ENTRIES(pcNames):
            iTop = Windows:GetTop(oForm, ENTRY(i, pcNames)).
            IF iTop LE iLast THEN
                RETURN SUBSTITUTE("&1 at &2 is above &3 at &4", ENTRY(i, pcNames), iTop, ENTRY(i - 1, pcNames), iLast).
            iLast = iTop.
        END.
        RETURN "".
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StillTurnsPagesInTheTableOnly():
        DEFINE VARIABLE cTables AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        DO i = 1 TO 12:
            cTables = cTables + SUBSTITUTE(",t&1:&1:0:0:0", i).
        END.
        oApp:Preferences:SetPageSize(10).
        AnswerStats(SUBSTRING(cTables, 2)).
        Windows:PressIn(oForm, "table-only").
        Windows:PressIn(oForm, "page-3").
        Assert:Equals("2 / 2", GetText("page")).
    END METHOD.

    /* Nothing may be cut off at the side */
    @Test.
    METHOD PUBLIC VOID CutsNothingOffInANarrowWindow():
        DEFINE VARIABLE cTables AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        /* Long texts in the footer: hundreds of tables, and marks */
        DO i = 1 TO 350:
            cTables = cTables + SUBSTITUTE(",t&1:&1:0:0:0", i).
        END.
        oApp:Preferences:SetPageSize(100).
        oApp:Marks:SaveRule("reads", "warning", 100).
        oApp:Marks:SaveRule("reads", "critical", 200).
        AnswerStats(SUBSTRING(cTables, 2)).
        /* The narrowest it goes */
        oForm:Width = 420.
        Windows:FindControl(oForm, "search"):Text = "t".
        Assert:IsTrue(IsVisible("page-sizes") AND IsVisible("page-1") AND IsVisible("page-4")).
        Assert:IsTrue(Windows:FindControl(oForm, "footer"):Right LE Windows:FindControl(oForm, "page-1"):Parent:Left).
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = TRUE.
        Assert:Equals("", Windows:FindCutOff(oForm)).
        Windows:PressIn(oForm, "table-only").
        Assert:Equals("", Windows:FindCutOff(oForm)).
        Windows:PressIn(oForm, "show-all").
        Windows:PressIn(oForm, "servers").
        Assert:Equals("", Windows:FindCutOff(oForm)).
    END METHOD.

    /* .NET made one column much narrower than the others when the window became narrow at once */
    @Test.
    METHOD PUBLIC VOID ShowsWholeHeadingsInANarrowWindow():
        DEFINE VARIABLE cTables AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cColumns AS CHARACTER NO-UNDO INITIAL "table_name,reads,creates,updates,deletes,total".
        DEFINE VARIABLE iWidth  AS INTEGER   NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        AnswerStats("a:9:0:0:0").
        oForm:Width = 420.
        Assert:Equals("", FindCutHeading()).
        iWidth = oGrid:Columns[1]:Width.
        oForm:Width = 900.
        oForm:Width = 420.
        Assert:Equals("", FindCutHeading()).
        /* The names get the same room whatever the size was before */
        Assert:IsTrue(ABSOLUTE(oGrid:Columns[1]:Width - iWidth) LE 2).
        /* With a scroll bar there is less room */
        DO i = 1 TO 60:
            cTables = cTables + SUBSTITUTE(",t&1:&1:0:0:0", i).
        END.
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats(SUBSTRING(cTables, 2)).
        DO i = 1 TO NUM-ENTRIES(cColumns):
            oApp:Monitor:View:ChooseSortColumn(ENTRY(i, cColumns)).
            oApp:Monitor:UpdateView().
            Assert:Equals("", FindCutHeading()).
        END.
        oForm:Width = 900.
        Assert:Equals("", FindCutHeading()).
    END METHOD.

    /* Compares pictures of the headings, because the app draws it */
    @Test.
    METHOD PUBLIC VOID ShowsTheDirectionOfTheSorting():
        AnswerStats("a:9:0:0:0,b:5:0:0:0").
        oForm:Width = 420.
        Assert:Equals("", FindArrow(4)).
        oApp:Monitor:View:ChooseSortColumn("updates").
        oApp:Monitor:UpdateView().
        Assert:Equals("7531", FindArrow(4)).
        oApp:Monitor:View:ChooseSortColumn("updates").
        oApp:Monitor:UpdateView().
        Assert:Equals("1357", FindArrow(4)).
        Assert:Equals("", FindArrow(6)).
    END METHOD.

    /* How many pixels each line of the arrow has, at the right side of a heading. Blank without an arrow */
    METHOD PRIVATE CHARACTER FindArrow ( INPUT piColumn AS INTEGER ):
        DEFINE VARIABLE oPicture AS System.Drawing.Bitmap    NO-UNDO.
        DEFINE VARIABLE oCell    AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE oMuted   AS System.Drawing.Color     NO-UNDO.
        DEFINE VARIABLE cArrow   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iCount   AS INTEGER   NO-UNDO.
        DEFINE VARIABLE iX       AS INTEGER   NO-UNDO.
        DEFINE VARIABLE iY       AS INTEGER   NO-UNDO.
        ASSIGN
            oMuted   = NEW Theme(oApp:Preferences):GetColor("muted")
            oPicture = NEW System.Drawing.Bitmap(oGrid:Width, oGrid:Height)
            oCell    = oGrid:GetCellDisplayRectangle(piColumn, -1, FALSE).
        oGrid:DrawToBitmap(oPicture, NEW System.Drawing.Rectangle(0, 0, oGrid:Width, oGrid:Height)).
        DO iY = oCell:Top + 3 TO oCell:Bottom - 4:
            iCount = 0.
            DO iX = oCell:Right - 13 TO oCell:Right - 4:
                IF oPicture:GetPixel(iX, iY):ToArgb() EQ oMuted:ToArgb() THEN iCount = iCount + 1.
            END.
            IF iCount GT 0 THEN cArrow = cArrow + STRING(iCount).
        END.
        oPicture:Dispose().
        RETURN cArrow.
    END METHOD.

    /* The first column that is too narrow for its heading or beyond the side of the table, or blank */
    METHOD PRIVATE CHARACTER FindCutHeading():
        DEFINE VARIABLE iNeeded AS INTEGER NO-UNDO.
        DEFINE VARIABLE iTotal  AS INTEGER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER NO-UNDO.
        DO i = 0 TO 6:
            ASSIGN
                iNeeded = TextRenderer:MeasureText(oGrid:Columns[i]:HeaderText, oGrid:ColumnHeadersDefaultCellStyle:Font):Width + 4
                iTotal  = iTotal + oGrid:Columns[i]:Width.
            /* With the arrow */
            IF oGrid:Columns[i]:Name EQ oApp:Monitor:View:SortColumn THEN iNeeded = iNeeded + 10.
            IF oGrid:Columns[i]:Width LT iNeeded OR iTotal GT oGrid:ClientSize:Width THEN
                RETURN SUBSTITUTE("&1 is &2 wide and needs &3, ends at &4 of &5", oGrid:Columns[i]:HeaderText, oGrid:Columns[i]:Width,
                    iNeeded, iTotal, oGrid:ClientSize:Width).
        END.
        RETURN "".
    END METHOD.

    METHOD PRIVATE LOGICAL IsVisible ( INPUT pcName AS CHARACTER ):
        RETURN CAST(oForm:Controls:Find(pcName, TRUE):GetValue(0), Control):Visible.
    END METHOD.

    METHOD PRIVATE VOID AnswerSessions():
        oServer:Answer("sessions", "~{'sessions':[~{'session_id':7,'username':'anna'~},~{'session_id':8,'username':'ben'~}]~}").
    END METHOD.

    METHOD PRIVATE VOID AnswerStats ( INPUT pcTables AS CHARACTER ):
        oServer:Answer("stats", TestApp:BuildStats(pcTables, "")).
    END METHOD.

    METHOD PRIVATE CHARACTER GetText ( INPUT pcName AS CHARACTER ):
        RETURN Windows:FindControl(oForm, pcName):Text.
    END METHOD.

    /* The cells after the pin */
    METHOD PRIVATE CHARACTER GetRow ( INPUT piRow AS INTEGER ):
        DEFINE VARIABLE cRow AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i    AS INTEGER   NO-UNDO.
        DO i = 1 TO 6:
            cRow = cRow + (IF i EQ 1 THEN "" ELSE "|") + STRING(oGrid:Rows[piRow]:Cells[i]:Value:ToString()).
        END.
        RETURN cRow.
    END METHOD.

    METHOD PRIVATE VOID Choose ( INPUT pcList AS CHARACTER, INPUT pcText AS CHARACTER ):
        ChooseIn(oForm, pcList, pcText).
    END METHOD.

    METHOD PRIVATE VOID ChooseIn ( INPUT poWindow AS Control, INPUT pcList AS CHARACTER, INPUT pcText AS CHARACTER ):
        DEFINE VARIABLE oList AS ComboBox NO-UNDO.
        oList = CAST(Windows:FindControl(poWindow, pcList), ComboBox).
        IF oList:FindStringExact(pcText) LT 0 THEN
            UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("&1 is not in the list &2", pcText, pcList), 0).
        oList:SelectedIndex = oList:FindStringExact(pcText).
    END METHOD.

    /* As if the key was pressed in the grid */
    METHOD PRIVATE VOID RaiseKey ( INPUT poKey AS Keys ):
        RaiseKeyIn(oGrid, poKey).
    END METHOD.

    METHOD PRIVATE VOID RaiseKeyIn ( INPUT poControl AS Control, INPUT poKey AS Keys ):
        DEFINE VARIABLE oArgs AS "System.Object[]" NO-UNDO.
        oArgs = CAST(System.Array:CreateInstance(Progress.Util.TypeHelper:GetType("System.Object"), 1), "System.Object[]").
        oArgs:SetValue(NEW KeyEventArgs(poKey), 0).
        Progress.Util.TypeHelper:GetType("System.Windows.Forms.Control"):GetMethod("OnKeyDown", CAST(Progress.Util.EnumHelper:Or(System.Reflection.BindingFlags:Instance,
            System.Reflection.BindingFlags:NonPublic), System.Reflection.BindingFlags)):Invoke(poControl, oArgs).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID OpensATableToItsIndexes():
        Assert:IsFalse(IsVisible("index-activity")).
        OpenIndexed().
        Assert:IsTrue(IsVisible("index-activity")).
        CAST(Windows:FindControl(oForm, "index-activity"), CheckBox):Checked = TRUE.
        AnswerSessions().
        AnswerIndexes().
        AnswerStats("a:7:0:0:0/name=0x/pk=5,b:0:0:0:0/pk=0").
        Assert:Equals(2, oGrid:RowCount).
        oGrid:CurrentCell = oGrid:Rows[0]:Cells[1].
        RaiseKey(Keys:Enter).
        Assert:Equals("Indexes of a shown", Announcer:LastText).
        Assert:Equals(5, oGrid:RowCount).
        Assert:Equals("pk (pu)|5|id|||", GetRow(1)).
        /* The mark spelt out */
        Assert:Equals("pk (pu)" + CHR(10) + "primary, unique", oGrid:Rows[1]:Cells[1]:ToolTipText).
        Assert:Equals("id", oGrid:Rows[1]:Cells[3]:ToolTipText).
        Assert:Equals("name", oGrid:Rows[2]:Cells[1]:ToolTipText).
        Assert:Equals("name|not counted|name, town|||", GetRow(2)).
        Assert:Equals("1 index is not counted (see -indexrangesize)|||||", GetRow(3)).
        Assert:Equals("b|-|-|-|-|-", GetRow(4)).
        /* Their texts are written over several columns */
        Draw().
        Windows:PressIn(oForm, "theme").
        Draw().
        Windows:PressIn(oForm, "theme").
        /* Indexes have no pins */
        oGrid:CurrentCell = oGrid:Rows[1]:Cells[1].
        RaiseKey(Keys:Space).
        RaiseKey(Keys:Enter).
        Assert:Equals(5, oGrid:RowCount).
        Assert:IsFalse(oApp:Marks:IsPinned("pk (pu)")).
        /* Open tables stay open */
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats("a:8:0:0:0/name=0x/pk=6,b:0:0:0:0/pk=0").
        Assert:Equals("pk (pu)|6|id|||", GetRow(1)).
        /* A narrow window has no room for the fields */
        oForm:Width = 460.
        Assert:Equals("name|n/a||||", GetRow(2)).
        Assert:Equals("name" + CHR(10) + "Fields: name, town", oGrid:Rows[2]:Cells[1]:ToolTipText).
        /* One tooltip for both */
        Assert:Equals("pk (pu)" + CHR(10) + "primary, unique" + CHR(10) + "Fields: id", oGrid:Rows[1]:Cells[1]:ToolTipText).
        Assert:Equals(oGrid:Rows[1]:Cells[1]:ToolTipText, oGrid:Rows[1]:Cells[2]:ToolTipText).
        Draw().
        oGrid:CurrentCell = oGrid:Rows[0]:Cells[1].
        RaiseKey(Keys:Enter).
        Assert:Equals(2, oGrid:RowCount).
        /* Without the toggle, the rows do not open, and nothing is left of it */
        RaiseKey(Keys:Enter).
        CAST(Windows:FindControl(oForm, "options"), CheckBox):Checked = TRUE.
        CAST(Windows:FindControl(oForm, "index-activity"), CheckBox):Checked = FALSE.
        Assert:Equals(2, oGrid:RowCount).
        Assert:Equals("a|8|-|-|-|8", GetRow(0)).
        Assert:Equals(0, oGrid:Rows[0]:Cells[1]:Style:Padding:Left).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysThatATableHasNoIndexReads():
        OpenIndexed().
        CAST(Windows:FindControl(oForm, "index-activity"), CheckBox):Checked = TRUE.
        AnswerSessions().
        AnswerStats("b:3:0:0:0/pk=0").
        oApp:Monitor:ToggleSection("b").
        Assert:Equals("Loading indexes...|||||", GetRow(1)).
        oServer:RefuseWith("indexes", "http", 500).
        Assert:Equals("The indexes could not be loaded.|||||", GetRow(1)).
        Assert:IsTrue(Windows:ShowsText(oForm, "Could not load the indexes. The server answered with an error (500).")).
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerIndexes().
        AnswerStats("b:3:0:0:0/pk=0").
        Assert:Equals("pk (u)|-||||", GetRow(1)).
        CAST(Windows:FindControl(oForm, "hide-inactive"), CheckBox):Checked = TRUE.
        Assert:Equals("No index reads|||||", GetRow(1)).
        /* Rows that were of an index are tables again */
        oApp:Monitor:ToggleSection("b").
        Assert:Equals(1, oGrid:RowCount).
        Assert:Equals("b|3|-|-|-|3", GetRow(0)).
        /* Only unique, and only primary */
        oApp:Monitor:Refresh().
        AnswerSessions().
        AnswerStats("b:3:0:0:0/pk=1,c:1:0:0:0/first=1").
        oApp:Monitor:ToggleSection("b").
        oApp:Monitor:ToggleSection("c").
        Assert:Equals("pk (u)" + CHR(10) + "unique", oGrid:Rows[1]:Cells[1]:ToolTipText).
        Assert:Equals("first (p)|1||||", GetRow(3)).
        Assert:Equals("first (p)" + CHR(10) + "primary", oGrid:Rows[3]:Cells[1]:ToolTipText).
    END METHOD.

    /* The same screen, but the server tells the reads of the indexes */
    METHOD PRIVATE VOID OpenIndexed():
        oApp:Connector:ShowDatabases().
        oServer:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales','index_activity':true~}]~}").
        /* The only one opens by itself */
        IF oApp:Monitor:Loading THEN AnswerSessions().
        oApp:Monitor:UpdateView().
    END METHOD.

    METHOD PRIVATE VOID AnswerIndexes():
        oServer:Answer("indexes", "~{'tables':["
            + "~{'table_name':'a','indexes':[~{'index_name':'name','fields':['name','town']~},"
            + "~{'index_name':'pk','primary':true,'unique':true,'fields':['id']~}]~},"
            + "~{'table_name':'b','indexes':[~{'index_name':'pk','unique':true~}]~},"
            + "~{'table_name':'c','indexes':[~{'index_name':'first','primary':true~}]~}]~}").
    END METHOD.

    /* As on screen, so that the painting of the rows runs */
    METHOD PRIVATE VOID Draw():
        DEFINE VARIABLE oPicture AS System.Drawing.Bitmap NO-UNDO.
        oPicture = NEW System.Drawing.Bitmap(oGrid:Width, oGrid:Height).
        oGrid:DrawToBitmap(oPicture, NEW System.Drawing.Rectangle(0, 0, oGrid:Width, oGrid:Height)).
        oPicture:Dispose().
    END METHOD.

END CLASS.
