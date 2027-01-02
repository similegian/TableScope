/* The activity of the tables of the chosen database, and of their indexes if the user opens them */

USING Progress.Json.ObjectModel.JsonArray.
USING System.Reflection.BindingFlags.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.Formatter.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.MonitorScreen INHERITS Progress.Windows.UserControl:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}
    {tablescope/ttIndex.i &access="PRIVATE" &name="ttIndex"}

    /* The rows of the grid: tables, and below an open one its indexes and what there is to say about them */
    DEFINE PRIVATE TEMP-TABLE ttLine NO-UNDO
        FIELD line_number AS INTEGER
        /* table, index or note */
        FIELD kind        AS CHARACTER
        FIELD table_name  AS CHARACTER CASE-SENSITIVE
        /* Of an index with its marks, or the note */
        FIELD line_text   AS CHARACTER
        /* The mark of an index spelt out, or blank */
        FIELD meaning     AS CHARACTER
        FIELD reads_text  AS CHARACTER
        FIELD field_names AS CHARACTER
        /* The reads are a dash, or not there */
        FIELD quiet       AS LOGICAL
        INDEX idx0 IS PRIMARY UNIQUE line_number.

    /* Of the grid. The first ones are 0 and 1 */
    DEFINE PRIVATE STATIC PROPERTY ColumnNames AS CHARACTER NO-UNDO
        INITIAL "pin,table_name,reads,creates,updates,deletes,total" GET. SET.

    DEFINE PRIVATE VARIABLE oApp           AS App              NO-UNDO.
    DEFINE PRIVATE VARIABLE oTheme         AS Theme            NO-UNDO.
    DEFINE PRIVATE VARIABLE oTimer         AS Timer            NO-UNDO.
    DEFINE PRIVATE VARIABLE oStale         AS MessageBar       NO-UNDO.
    DEFINE PRIVATE VARIABLE oProblem       AS MessageBar       NO-UNDO.
    DEFINE PRIVATE VARIABLE oRestarted     AS MessageBar       NO-UNDO.
    DEFINE PRIVATE VARIABLE oReset         AS MessageBar       NO-UNDO.
    DEFINE PRIVATE VARIABLE oNotCounted    AS MessageBar       NO-UNDO.
    DEFINE PRIVATE VARIABLE oSearch        AS TextBox          NO-UNDO.
    DEFINE PRIVATE VARIABLE oClearSearch   AS Button           NO-UNDO.
    DEFINE PRIVATE VARIABLE oSessions      AS ComboBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oWindows       AS ComboBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oHideInactive  AS CheckBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oIntervals     AS ComboBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oStatus        AS Label            NO-UNDO.
    DEFINE PRIVATE VARIABLE oTotals        AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oTotalLabels   AS Label            NO-UNDO EXTENT 4.
    DEFINE PRIVATE VARIABLE oGrid          AS DataGridView     NO-UNDO.
    /* Whether the grid calls back for cells and rows. Only the dark theme and the indexes need it */
    DEFINE PRIVATE VARIABLE lPaintsCells   AS LOGICAL          NO-UNDO.
    DEFINE PRIVATE VARIABLE lPaintsRows    AS LOGICAL          NO-UNDO.
    DEFINE PRIVATE VARIABLE oIndexActivity AS CheckBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oEmpty         AS Label            NO-UNDO.
    DEFINE PRIVATE VARIABLE oFooter        AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oFooterText    AS Label            NO-UNDO.
    DEFINE PRIVATE VARIABLE oPageSizes     AS ComboBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oPageButtons   AS Button           NO-UNDO EXTENT 4.
    DEFINE PRIVATE VARIABLE oPageText      AS Label            NO-UNDO.

    /* The IDs of the sessions in the list, after "All sessions" */
    DEFINE PRIVATE VARIABLE cSessionIds    AS CHARACTER        NO-UNDO.
    DEFINE PRIVATE VARIABLE cSessionTexts  AS CHARACTER        NO-UNDO INITIAL ?.
    DEFINE PRIVATE VARIABLE iShownVersion  AS INTEGER          NO-UNDO INITIAL ?.
    /* While the app and not the user changes the controls */
    DEFINE PRIVATE VARIABLE lUpdating      AS LOGICAL          NO-UNDO.

    DEFINE PRIVATE VARIABLE oOrder         AS Control          NO-UNDO EXTENT.
    DEFINE PRIVATE VARIABLE lNarrow        AS LOGICAL          NO-UNDO.
    DEFINE PRIVATE VARIABLE oOptions       AS FlowLayoutPanel  NO-UNDO.
    DEFINE PRIVATE VARIABLE oOptionsButton AS CheckBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oKeepOnTop     AS CheckBox         NO-UNDO.

    /* Everything above the table but the messages, and what replaces it if the user wants only the table */
    DEFINE PRIVATE VARIABLE oControls      AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oSlimBar       AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oSlimText      AS Label            NO-UNDO.
    DEFINE PRIVATE VARIABLE oExport        AS Button           NO-UNDO.
    DEFINE PRIVATE VARIABLE oSlimExport    AS Button           NO-UNDO.

    /* The column with the arrow, and its direction */
    DEFINE PRIVATE VARIABLE cSortShown     AS CHARACTER        NO-UNDO.
    DEFINE PRIVATE VARIABLE lSortShownDown AS LOGICAL          NO-UNDO.

    /* What screen readers were told about the last refresh */
    DEFINE PRIVATE VARIABLE cAnnounced     AS CHARACTER        NO-UNDO.

    /* Keep on top or table only, which are about the whole window */
    DEFINE PUBLIC EVENT WindowOptionChanged SIGNATURE VOID ().

    CONSTRUCTOR PUBLIC MonitorScreen ( INPUT poApp AS App, INPUT poTheme AS Theme ):

        SUPER().
        ASSIGN
            oApp            = poApp
            oTheme          = poTheme
            THIS-OBJECT:Tag = BOX("background")
            oStale          = NEW MessageBar(oTheme)
            oProblem        = NEW MessageBar(oTheme)
            oRestarted      = NEW MessageBar(oTheme)
            oReset          = NEW MessageBar(oTheme)
            oNotCounted     = NEW MessageBar(oTheme)
            oNotCounted:Quiet = TRUE
            oStatus         = oTheme:CreateLabel("", "muted")
            oStatus:Dock    = DockStyle:Top
            oStatus:Padding = NEW Padding(10, 5, 0, 5)
            oStatus:Name    = "status"
            oEmpty          = oTheme:CreateLabel("", "muted")
            oEmpty:Dock     = DockStyle:Fill
            oEmpty:AutoSize = FALSE
            oEmpty:Padding  = NEW Padding(16)
            oEmpty:Visible  = FALSE.
        CreateGrid().
        CreateTotals().
        CreateFooter().

        /* The last one added is docked first */
        THIS-OBJECT:Controls:Add(oGrid).
        THIS-OBJECT:Controls:Add(oEmpty).
        THIS-OBJECT:Controls:Add(oFooter).
        THIS-OBJECT:Controls:Add(oTotals).
        THIS-OBJECT:Controls:Add(oNotCounted).
        THIS-OBJECT:Controls:Add(oRestarted).
        THIS-OBJECT:Controls:Add(oReset).
        THIS-OBJECT:Controls:Add(oProblem).
        THIS-OBJECT:Controls:Add(oStatus).
        oControls = CreateControls().
        THIS-OBJECT:Controls:Add(oOptions).
        THIS-OBJECT:Controls:Add(oControls).
        CreateSlimBar().
        THIS-OBJECT:Controls:Add(oSlimBar).
        THIS-OBJECT:Controls:Add(oStale).
        Theme:OrderTabs(THIS-OBJECT).
        oFooter:TabIndex = THIS-OBJECT:Controls:Count.
        oOrder = Theme:GetOrder(THIS-OBJECT).

        ASSIGN
            oTimer          = NEW Timer()
            oTimer:Interval = 1000.
        oTimer:Tick:Subscribe(OnTick).
        oApp:Monitor:Changed:Subscribe(OnChanged).
        THIS-OBJECT:Disposed:Subscribe(OnDisposed).
        PaintGrid().

    END CONSTRUCTOR.

    /* In a narrow window, what is rarely used is behind a button, and texts are shorter */
    METHOD PUBLIC VOID SetNarrow ( INPUT plNarrow AS LOGICAL ):
        ASSIGN
            lNarrow                 = plNarrow
            oOptionsButton:Visible  = lNarrow
            oTotals:Height          = (IF lNarrow THEN 58 ELSE 64)
            oGrid:Columns[0]:Width  = (IF lNarrow THEN 32 ELSE 44)
            oGrid:Font              = (IF lNarrow THEN oTheme:SmallFixedFont ELSE oTheme:FixedFont)
            oGrid:ColumnHeadersDefaultCellStyle:Font = (IF lNarrow THEN oTheme:SmallStrongFont ELSE oTheme:StrongFont)
            iShownVersion           = ?.
        ShareWidths().
        ShowParts().
        UpdateScreen().
    END METHOD.

    /* The column with the names takes the rest. If .NET shared out all of them, some would get too little after a change of the size */
    METHOD PRIVATE VOID ShareWidths():
        DEFINE VARIABLE iWidth AS INTEGER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER NO-UNDO.
        /* The names get a bit more than two of the five others. There is always room for a scroll bar */
        iWidth = INTEGER(TRUNCATE((oGrid:ClientSize:Width - oGrid:Columns[0]:Width - SystemInformation:VerticalScrollBarWidth) / 7.2, 0)).
        /* No heading may be cut off, and the numbers need about as much */
        DO i = 2 TO 6:
            iWidth = MAXIMUM(iWidth, MeasureHeading(i) + 6).
        END.
        DO i = 2 TO 6:
            /* Only the sorted one has room for the arrow, because a narrow window has too little for all */
            oGrid:Columns[i]:Width = (IF ENTRY(i + 1, ColumnNames) NE cSortShown THEN iWidth
                ELSE MAXIMUM(iWidth, MeasureHeading(i) + 6 + 10)).
        END.
    END METHOD.

    METHOD PRIVATE INTEGER MeasureHeading ( INPUT piColumn AS INTEGER ):
        RETURN TextRenderer:MeasureText(oGrid:Columns[piColumn]:HeaderText, oGrid:ColumnHeadersDefaultCellStyle:Font):Width.
    END METHOD.

    /* The arrow of .NET is far from the heading, and moves the headings without one */
    METHOD PRIVATE VOID OnGridPaint ( INPUT poSender AS System.Object, INPUT poArgs AS PaintEventArgs ):
        DEFINE VARIABLE oPlace  AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE iColumn AS INTEGER                  NO-UNDO.
        iColumn = LOOKUP(cSortShown, ColumnNames) - 1.
        IF iColumn LT 1 THEN RETURN.
        oPlace = oGrid:GetCellDisplayRectangle(iColumn, -1, FALSE).
        IF oPlace:Width EQ 0 THEN RETURN.
        /* The names are on the left, the numbers on the right */
        oTheme:PaintArrow(poArgs:Graphics,
            (IF iColumn EQ 1 THEN oPlace:Left + MeasureHeading(iColumn) + 4 ELSE oPlace:Right - 12),
            oPlace:Top + INTEGER(TRUNCATE(oPlace:Height / 2, 0)) - 1, lSortShownDown).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnGridResized ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        ShareWidths().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PUBLIC VOID SetTableOnly ( INPUT plTableOnly AS LOGICAL ):
        oApp:Preferences:SetTableOnly(plTableOnly).
        ShowParts().
        UpdateScreen().
        WindowOptionChanged:Publish().
        /* The control that had the focus may be hidden now */
        IF plTableOnly THEN oGrid:Select(). ELSE oSearch:Select().
    END METHOD.

    METHOD PRIVATE VOID ShowParts():
        DEFINE VARIABLE lAll AS LOGICAL NO-UNDO.
        lAll = NOT oApp:Preferences:TableOnly.
        ASSIGN
            oSlimBar:Visible  = NOT lAll
            oControls:Visible = lAll
            oStatus:Visible   = lAll
            oOptions:Visible  = lAll AND (NOT lNarrow OR oOptionsButton:Checked).
        Theme:KeepOrder(THIS-OBJECT, oOrder).
    END METHOD.

    METHOD PUBLIC VOID OpenScreen():
        oTimer:Start().
        oApp:Monitor:Open().
        /* Otherwise the first button of the window has it, with a thick frame */
        IF oApp:Preferences:TableOnly THEN oGrid:Select(). ELSE oSearch:Select().
    END METHOD.

    METHOD PUBLIC VOID CloseScreen():
        oTimer:Stop().
        oApp:Monitor:CloseScreen().
    END METHOD.

    METHOD PRIVATE VOID OnDisposed ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oApp:Monitor:Changed:Unsubscribe(OnChanged).
        oTimer:Dispose().
    END METHOD.

    /* The colours of the grid, which PaintAll does not know */
    METHOD PUBLIC VOID PaintGrid():

        DEFINE VARIABLE oStyle AS DataGridViewCellStyle NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER               NO-UNDO.

        ASSIGN
            oGrid:BackgroundColor     = oTheme:GetColor("background")
            oGrid:GridColor           = oTheme:GetColor("border")
            oStyle                    = oGrid:ColumnHeadersDefaultCellStyle
            oStyle:BackColor          = oTheme:GetColor("bar")
            oStyle:ForeColor          = oTheme:GetColor("text")
            oStyle:SelectionBackColor = oTheme:GetColor("bar")
            oStyle:SelectionForeColor = oTheme:GetColor("text")
            oStyle                    = oGrid:DefaultCellStyle
            oStyle:BackColor          = oTheme:GetColor("surface")
            oStyle:ForeColor          = oTheme:GetColor("text")
            oStyle:SelectionBackColor = oTheme:GetColor("selected")
            oStyle:SelectionForeColor = oTheme:GetColor("text").
        DO i = 2 TO 6:
            oGrid:Columns[i]:DefaultCellStyle:ForeColor = oTheme:GetColor(ENTRY(i + 1, ColumnNames)).
        END.
        iShownVersion = ?.
        UpdateScreen().

    END METHOD.

    /* .NET calls these for every cell and row, so they are only there while something needs them */
    METHOD PRIVATE VOID SetPainting():
        DEFINE VARIABLE lCells AS LOGICAL NO-UNDO.
        DEFINE VARIABLE lRows  AS LOGICAL NO-UNDO.
        ASSIGN
            lRows  = oApp:Monitor:IndexActivity
            lCells = lRows OR oTheme:IsDark.
        IF lCells NE lPaintsCells THEN DO:
            lPaintsCells = lCells.
            IF lCells THEN oGrid:CellPainting:Subscribe(OnCellPainting).
            ELSE oGrid:CellPainting:Unsubscribe(OnCellPainting).
        END.
        IF lRows NE lPaintsRows THEN DO:
            lPaintsRows = lRows.
            IF lRows THEN oGrid:RowPostPaint:Subscribe(OnRowPainted).
            ELSE oGrid:RowPostPaint:Unsubscribe(OnRowPainted).
        END.
    END METHOD.

    METHOD PRIVATE VOID UpdateScreen():

        DEFINE VARIABLE oMonitor   AS Monitor   NO-UNDO.
        DEFINE VARIABLE oView      AS TableView NO-UNDO.
        DEFINE VARIABLE cUpdated   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cRestarted AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cTime      AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cWindow    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cRefresh   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE lNothing   AS LOGICAL   NO-UNDO.
        DEFINE VARIABLE i          AS INTEGER   NO-UNDO.

        ASSIGN
            oMonitor  = oApp:Monitor
            oView     = oMonitor:View
            lUpdating = TRUE.
        IF lNarrow THEN
            cUpdated = Formatter:FormatTime(oMonitor:LastUpdated).
        ELSE
            cUpdated = Formatter:FormatTimestamp(oMonitor:LastUpdated).
        cRestarted = Formatter:FormatTimestamp(oMonitor:RestartedAt).
        cTime      = Formatter:FormatTime(oMonitor:LastUpdated).
        cWindow    = Formatter:FormatWindow(oApp:Preferences:ComparisonWindow).
        cRefresh   = Formatter:FormatAutoRefresh(oApp:Preferences:RefreshInterval, oMonitor:SecondsUntilRefresh).

        oStale:ShowMessage(IF oMonitor:Stale AND oMonitor:HasData
            THEN "Data is stale. Last successful refresh: " + cUpdated ELSE "", "warning", "", "").
        oProblem:ShowMessage(IF oMonitor:ErrorMessage EQ "" AND oMonitor:IndexActivity THEN oMonitor:IndexError
            ELSE oMonitor:ErrorMessage, "danger", "", "").
        oRestarted:ShowMessage(IF oMonitor:RestartedAt NE ""
            THEN SUBSTITUTE("The database started counting again at &1, after a restart or a reset of its statistics. Earlier activity is not included.",
                cRestarted) ELSE "", "surface", "", "").
        oReset:ShowMessage(DescribeReset(), "surface", "", "").
        oNotCounted:ShowMessage(IF oView:NotCountedCount GT 0 AND NOT oApp:Preferences:TableOnly
            THEN SUBSTITUTE(IF lNarrow THEN "&1 of &2 tables are not counted (see -tablerangesize)."
                ELSE "The database does not count the activity of &1 of &2 tables. In OpenEdge, -tablerangesize sets how many it counts.",
                oView:NotCountedCount, oView:TableCount) ELSE "", "surface", "", "").

        UpdateSessions().
        ShowChoice(oWindows, LOOKUP(oApp:Preferences:ComparisonWindow, Preferences:ComparisonWindows) - 1).
        ShowChoice(oIntervals, LOOKUP(STRING(oApp:Preferences:RefreshInterval), Preferences:RefreshIntervals) - 1).
        ShowChoice(oPageSizes, LOOKUP(STRING(oApp:Preferences:PageSize), Preferences:PageSizes) - 1).
        ASSIGN
            oHideInactive:Checked = oApp:Preferences:HideInactive
            oExport:Enabled       = oMonitor:HasData
            oSlimExport:Enabled   = oMonitor:HasData
            oKeepOnTop:Checked    = oApp:Preferences:KeepOnTop
            oIndexActivity:Visible = oMonitor:IndexSupported
            oIndexActivity:Checked = oApp:Preferences:IndexActivity
            oGrid:Columns[1]:ToolTipText = "Click to sort. F3 sorts by the current column."
                + (IF oMonitor:IndexActivity THEN " Click a name, or press Enter in its row, for its indexes." ELSE "").

        IF lNarrow THEN
            oStatus:Text = (IF oMonitor:HasData THEN cUpdated ELSE IF oMonitor:Loading THEN "Loading..." ELSE "") + "   " + cWindow
                + (IF oMonitor:SecondsUntilRefresh EQ ? THEN "" ELSE SUBSTITUTE("   next in &1s", oMonitor:SecondsUntilRefresh)).
        ELSE oStatus:Text = (IF oMonitor:Loading THEN "Loading table activity...     "
                        ELSE IF oMonitor:HasData THEN "Last updated " + cUpdated + "     "
                        ELSE "")
            + "Window: " + cWindow + "     " + cRefresh.

        /* The controls that would show it are hidden */
        oSlimText:Text = DescribeDatabase()
            + (IF oApp:Selection:SessionId EQ ? THEN "" ELSE SUBSTITUTE(", session &1", oApp:Selection:SessionId))
            + (IF oView:SearchTerm EQ "" AND NOT oApp:Preferences:HideInactive THEN "" ELSE ", filtered")
            + "   " + (IF oMonitor:HasData THEN cTime ELSE IF oMonitor:Loading THEN "Loading..." ELSE "")
            + (IF oMonitor:SecondsUntilRefresh EQ ? THEN "" ELSE SUBSTITUTE("   next in &1s", oMonitor:SecondsUntilRefresh)).

        DO i = 1 TO 4:
            /* Zeros would look like no activity */
            oTotalLabels[i]:Text = (IF oMonitor:HasData THEN Formatter:FormatSummary(oView:Totals[i]) ELSE "...").
        END.

        /* If the first load fails, whether there is any activity is unknown, so only the error is shown */
        lNothing = oMonitor:ErrorMessage NE "" AND NOT oMonitor:HasData.
        ASSIGN
            oTotals:Visible = NOT lNothing AND NOT oApp:Preferences:TableOnly
            /* Without it, nobody could see that there are more pages */
            oFooter:Visible = NOT lNothing AND (NOT oApp:Preferences:TableOnly OR oView:PageCount GT 1)
            oEmpty:Text     = (IF lNothing OR oMonitor:Loading OR oView:RowCount GT 0 THEN "" ELSE DescribeNothing())
            oEmpty:Visible  = oEmpty:Text NE ""
            oGrid:Visible   = NOT lNothing AND oEmpty:Text EQ "".
        Theme:KeepOrder(THIS-OBJECT, oOrder).
        SetPainting().

        IF oView:Version NE iShownVersion THEN DO:
            iShownVersion = oView:Version.
            FillGrid().
            UpdateFooter().
        END.
        AnnounceRefresh(cTime).

        FINALLY:
            lUpdating = FALSE.
        END FINALLY.

    END METHOD.

    METHOD PRIVATE CHARACTER DescribeReset():
        CASE oApp:Monitor:ResetReading:
            WHEN "reading" THEN RETURN "Resetting... Wait until this is done before you start what you want to measure.".
            WHEN "done"    THEN RETURN "Reset done.".
            WHEN "failed"  THEN RETURN SUBSTITUTE(
                "The Reset could not read new counters. Tables count from the data of &1, and indexes show ... until the next Reset.",
                Formatter:FormatTimestamp(oApp:Monitor:ResetFrom)).
            OTHERWISE RETURN "".
        END CASE.
    END METHOD.

    /* Only while auto-refresh is off. The messages announce themselves */
    METHOD PRIVATE VOID AnnounceRefresh ( INPUT pcTime AS CHARACTER ):
        DEFINE VARIABLE cText AS CHARACTER NO-UNDO.
        IF oApp:Preferences:RefreshInterval EQ 0 THEN
            cText = (IF oApp:Monitor:Loading THEN "Loading table activity"
                     ELSE IF oApp:Monitor:HasData AND NOT oApp:Monitor:Stale THEN "Last updated " + pcTime
                     ELSE "").
        IF cText EQ cAnnounced THEN RETURN.
        cAnnounced = cText.
        IF cText NE "" THEN Announcer:Announce(THIS-OBJECT, cText, FALSE).
    END METHOD.

    METHOD PRIVATE CHARACTER DescribeDatabase():
        DEFINE VARIABLE cLabel AS CHARACTER NO-UNDO.
        cLabel = JsonReader:GetText(oApp:Selection:GetDatabase(), "label").
        IF cLabel EQ ? OR cLabel EQ "" THEN cLabel = oApp:Selection:DatabaseId.
        RETURN (IF cLabel EQ ? THEN "" ELSE cLabel).
    END METHOD.

    METHOD PRIVATE CHARACTER DescribeNothing():
        IF oApp:Monitor:View:TableCount GT 0 THEN
            RETURN "No tables match. Change the filter or turn off Hide inactive to see more tables.".
        IF oApp:Selection:SessionId NE ? THEN
            RETURN "The server has no numbers for the selected session. It may have just ended.".
        RETURN "No table activity data is available for this database.".
    END METHOD.

    /* Only if something changed, because this closes the list while the user has it open */
    METHOD PRIVATE VOID UpdateSessions():

        DEFINE VARIABLE oList  AS JsonArray NO-UNDO.
        DEFINE VARIABLE cIds   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cTexts AS CHARACTER NO-UNDO INITIAL "All sessions".
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.

        oList = oApp:Selection:Sessions.
        DO i = 1 TO oList:Length:
            ASSIGN
                cIds   = cIds + "," + STRING(JsonReader:GetCount(oList:GetJsonObject(i), "session_id"))
                cTexts = cTexts + CHR(1) + Formatter:FormatSession(oList:GetJsonObject(i)).
        END.
        /* After a failed start. Without it, the list would show all sessions as chosen, and nobody could choose them */
        IF oApp:Selection:SessionId NE ? AND NOT VALID-OBJECT(oApp:Selection:GetSession()) THEN
            ASSIGN
                cIds   = cIds + "," + STRING(oApp:Selection:SessionId)
                cTexts = cTexts + CHR(1) + SUBSTITUTE("&1 - not checked", oApp:Selection:SessionId).
        IF cTexts NE cSessionTexts OR cSessionTexts EQ ? THEN DO:
            ASSIGN
                cSessionIds   = cIds
                cSessionTexts = cTexts.
            oSessions:BeginUpdate().
            oSessions:Items:Clear().
            DO i = 1 TO NUM-ENTRIES(cTexts, CHR(1)):
                oSessions:Items:Add(ENTRY(i, cTexts, CHR(1))).
            END.
            oSessions:EndUpdate().
        END.
        ShowChoice(oSessions, (IF oApp:Selection:SessionId EQ ? THEN 0
                               ELSE MAXIMUM(0, LOOKUP(STRING(oApp:Selection:SessionId), cSessionIds) - 1))).

    END METHOD.

    /* In an open list, the item under the mouse is the selected one, so leave it. A list that was just filled has none */
    METHOD PRIVATE VOID ShowChoice ( INPUT poList AS ComboBox, INPUT piIndex AS INTEGER ):
        IF poList:DroppedDown AND poList:SelectedIndex GE 0 THEN RETURN.
        poList:SelectedIndex = piIndex.
    END METHOD.

    /* Keeps the rows that are there, so that the grid does not jump back to the top at every refresh */
    METHOD PRIVATE VOID FillGrid():

        DEFINE VARIABLE oRow  AS DataGridViewRow NO-UNDO.
        DEFINE VARIABLE iRow  AS INTEGER         NO-UNDO.
        DEFINE VARIABLE iLine AS INTEGER         NO-UNDO.
        DEFINE VARIABLE i     AS INTEGER         NO-UNDO.

        oApp:Monitor:View:GetPage(OUTPUT TABLE ttRow).
        EMPTY TEMP-TABLE ttLine.
        FOR EACH ttRow BY ttRow.position:
            AddLine("table", ttRow.table_name, "").
            IF oApp:Monitor:IsSectionOpen(ttRow.table_name) THEN AddSection(ttRow.table_name).
        END.
        FIND LAST ttLine NO-ERROR.
        iLine = (IF AVAILABLE ttLine THEN ttLine.line_number ELSE 0).

        oGrid:SuspendLayout().
        IF iLine EQ 0 THEN
            oGrid:Rows:Clear().
        ELSE IF oGrid:RowCount NE iLine THEN
            oGrid:RowCount = iLine.

        FOR EACH ttLine BY ttLine.line_number:
            ASSIGN
                oRow     = oGrid:Rows[iRow]
                iRow     = iRow + 1
                oRow:Tag = BOX(ttLine.kind).
            IF ttLine.kind EQ "table" THEN DO:
                FIND ttRow WHERE ttRow.table_name EQ ttLine.table_name.
                FillTableRow(oRow).
            END.
            ELSE
                FillIndexRow(oRow).
        END.
        IF oApp:Monitor:IndexActivity THEN oGrid:Invalidate().

        /* Not at every refresh, because users can change the widths */
        IF cSortShown NE oApp:Monitor:View:SortColumn THEN DO:
            cSortShown = oApp:Monitor:View:SortColumn.
            DO i = 2 TO 6:
                /* Room for the arrow */
                oGrid:Columns[i]:HeaderCell:Style:Padding = NEW Padding(0, 0, (IF ENTRY(i + 1, ColumnNames) EQ cSortShown THEN 10 ELSE 0), 0).
            END.
            ShareWidths().
        END.
        IF lSortShownDown NE oApp:Monitor:View:SortDescending THEN DO:
            lSortShownDown = oApp:Monitor:View:SortDescending.
            oGrid:Invalidate().
        END.
        /* A selected row hides the colours of its severity */
        IF NOT oGrid:Focused THEN oGrid:ClearSelection().

        FINALLY:
            oGrid:ResumeLayout().
        END FINALLY.

    END METHOD.

    METHOD PRIVATE VOID AddLine ( INPUT pcKind AS CHARACTER, INPUT pcTable AS CHARACTER, INPUT pcLabel AS CHARACTER ):
        DEFINE VARIABLE iLine AS INTEGER NO-UNDO.
        FIND LAST ttLine NO-ERROR.
        iLine = (IF AVAILABLE ttLine THEN ttLine.line_number ELSE 0).
        CREATE ttLine.
        ASSIGN
            ttLine.line_number = iLine + 1
            ttLine.kind        = pcKind
            ttLine.table_name  = pcTable
            ttLine.line_text       = pcLabel.
    END METHOD.

    METHOD PRIVATE VOID AddSection ( INPUT pcTable AS CHARACTER ):

        DEFINE VARIABLE cNote       AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iNotCounted AS INTEGER   NO-UNDO.

        oApp:Monitor:GetSection(pcTable, OUTPUT TABLE ttIndex, OUTPUT cNote, OUTPUT iNotCounted).
        FOR EACH ttIndex BY ttIndex.position:
            AddLine("index", pcTable, ttIndex.index_name + (IF ttIndex.is_primary AND ttIndex.is_unique THEN " (pu)"
                ELSE IF ttIndex.is_primary THEN " (p)" ELSE IF ttIndex.is_unique THEN " (u)" ELSE "")).
            ASSIGN
                ttLine.meaning     = (IF ttIndex.is_primary AND ttIndex.is_unique THEN "primary, unique"
                                      ELSE IF ttIndex.is_primary THEN "primary" ELSE IF ttIndex.is_unique THEN "unique" ELSE "")
                ttLine.field_names = ttIndex.field_names
                ttLine.quiet       = NOT ttIndex.counted OR ttIndex.reads EQ ? OR ttIndex.reads EQ 0
                ttLine.reads_text  = (IF NOT ttIndex.counted THEN (IF lNarrow THEN "n/a" ELSE "not counted")
                                      ELSE IF ttIndex.reads EQ ? THEN "..."
                                      ELSE IF lNarrow AND ttIndex.reads GE 100000 THEN Formatter:FormatSummary(ttIndex.reads)
                                      ELSE Formatter:FormatCell(ttIndex.reads)).
        END.

        CASE cNote:
            WHEN "loading" THEN AddLine("note", pcTable, "Loading indexes...").
            WHEN "failed"  THEN AddLine("note", pcTable, "The indexes could not be loaded.").
            WHEN "unknown" THEN AddLine("note", pcTable, "The indexes of this table are not known.").
            WHEN "none"    THEN AddLine("note", pcTable, "No indexes").
            WHEN "idle"    THEN AddLine("note", pcTable, "No index reads").
        END CASE.
        /* Also those that are hidden */
        IF iNotCounted GT 0 THEN
            AddLine("note", pcTable, SUBSTITUTE("&1 not counted (see &2)",
                (IF iNotCounted EQ 1 THEN "1 index is" ELSE STRING(iNotCounted) + " indexes are"),
                (IF oApp:Selection:SessionId EQ ? THEN "-indexrangesize" ELSE "-userindexrangesize"))).

    END METHOD.

    /* From ttRow */
    METHOD PRIVATE VOID FillTableRow ( INPUT poRow AS DataGridViewRow ):

        DEFINE VARIABLE oCell    AS DataGridViewCell     NO-UNDO.
        DEFINE VARIABLE oMuted   AS System.Drawing.Color NO-UNDO.
        DEFINE VARIABLE oNoColor AS System.Drawing.Color NO-UNDO.
        DEFINE VARIABLE cText    AS CHARACTER            NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER              NO-UNDO.

        ASSIGN
            oMuted                        = oTheme:GetColor("muted")
            oNoColor                      = System.Drawing.Color:Empty
            poRow:Cells[0]:Value          = BOX(ttRow.pinned)
            poRow:Cells[1]:Value          = BOX(ttRow.table_name)
            poRow:Cells[1]:ToolTipText    = ttRow.table_name
            /* Room for the chevron */
            poRow:Cells[1]:Style:Padding  = NEW Padding((IF oApp:Monitor:IndexActivity THEN 14 ELSE 0), 0, 0, 0)
            poRow:Cells[1]:Style:ForeColor = oNoColor
            poRow:DefaultCellStyle:BackColor = (
                IF ttRow.row_severity EQ "critical" THEN oTheme:GetColor("row-critical")
                ELSE IF ttRow.row_severity EQ "warning" THEN oTheme:GetColor("row-warning")
                ELSE IF ttRow.pinned THEN oTheme:GetColor("row-pinned")
                ELSE oNoColor).
        DO i = 1 TO 5:
            oCell = poRow:Cells[i + 1].
            IF ttRow.counted THEN
                /* In a narrow window only a sign, in front so that the digits line up */
                cText = (IF lNarrow THEN oTheme:GetSign(ttRow.cell_severity[i]) ELSE "")
                    + (IF lNarrow AND ttRow.metric_value[i] GE 100000 THEN Formatter:FormatSummary(ttRow.metric_value[i])
                         ELSE Formatter:FormatCell(ttRow.metric_value[i]))
                    /* Not only the colour shows it */
                    + (IF ttRow.cell_severity[i] EQ "" OR lNarrow THEN ""
                       ELSE IF ttRow.cell_severity[i] EQ "critical" THEN "  CRIT"
                       ELSE "  WARN").
            ELSE
                cText = (IF i NE 5 THEN "" ELSE IF lNarrow THEN "n/a" ELSE "not counted").
            ASSIGN
                /* What a narrow window leaves out */
                oCell:ToolTipText     = (IF NOT lNarrow THEN ""
                                         ELSE IF NOT ttRow.counted THEN "not counted"
                                         ELSE Formatter:FormatCell(ttRow.metric_value[i]) + " " + ttRow.cell_severity[i])
                oCell:Value           = BOX(cText)
                oCell:Style:BackColor = (IF ttRow.cell_severity[i] EQ "" THEN oNoColor ELSE oTheme:GetColor("cell-" + ttRow.cell_severity[i]))
                oCell:Style:ForeColor = (IF ttRow.cell_severity[i] NE "" THEN oTheme:GetColor("cell-" + ttRow.cell_severity[i] + "-text")
                                         ELSE IF ttRow.metric_value[i] EQ 0 THEN oMuted
                                         ELSE oNoColor).
        END.

    END METHOD.

    /* From ttLine, an index or a note */
    METHOD PRIVATE VOID FillIndexRow ( INPUT poRow AS DataGridViewRow ):

        DEFINE VARIABLE oCell    AS DataGridViewCell     NO-UNDO.
        DEFINE VARIABLE oNoColor AS System.Drawing.Color NO-UNDO.
        DEFINE VARIABLE lIndex   AS LOGICAL              NO-UNDO.
        DEFINE VARIABLE cTip     AS CHARACTER            NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER              NO-UNDO.

        /* A cell has only one tooltip, so it spells out the mark, and in a narrow window it has the fields too */
        cTip = ttLine.line_text + (IF ttLine.meaning EQ "" THEN "" ELSE CHR(10) + ttLine.meaning)
            + (IF NOT lNarrow OR ttLine.field_names EQ "" THEN "" ELSE CHR(10) + "Fields: " + ttLine.field_names).
        ASSIGN
            lIndex                           = ttLine.kind EQ "index"
            oNoColor                         = System.Drawing.Color:Empty
            poRow:DefaultCellStyle:BackColor = oNoColor
            poRow:Cells[0]:Value             = BOX(FALSE).
        DO i = 1 TO 6:
            oCell = poRow:Cells[i].
            ASSIGN
                oCell:Value           = BOX("")
                oCell:Style:BackColor = oNoColor
                oCell:Style:ForeColor = oNoColor
                oCell:Style:Padding   = NEW Padding(0)
                /* A narrow window has no room for the fields */
                oCell:ToolTipText     = (IF NOT lIndex THEN ttLine.line_text
                                         ELSE IF lNarrow OR i EQ 1 THEN cTip
                                         ELSE IF i GT 2 THEN ttLine.field_names
                                         ELSE "").
        END.
        ASSIGN
            poRow:Cells[1]:Value         = BOX(ttLine.line_text)
            poRow:Cells[1]:Style:Padding = NEW Padding((IF lNarrow THEN 14 ELSE 20), 0, 0, 0).
        IF NOT lIndex THEN DO:
            poRow:Cells[1]:Style:ForeColor = oTheme:GetColor("muted").
            RETURN.
        END.
        ASSIGN
            poRow:Cells[2]:Value           = BOX(ttLine.reads_text)
            poRow:Cells[2]:Style:ForeColor = (IF ttLine.quiet THEN oTheme:GetColor("muted") ELSE oNoColor).
        /* Written over the columns that follow */
        IF NOT lNarrow THEN poRow:Cells[3]:Value = BOX(ttLine.field_names).

    END METHOD.

    METHOD PRIVATE CHARACTER GetRowKind ( INPUT piRow AS INTEGER ):
        DEFINE VARIABLE oKind AS System.Object NO-UNDO.
        oKind = oGrid:Rows[piRow]:Tag.
        RETURN (IF VALID-OBJECT(oKind) THEN STRING(UNBOX(oKind)) ELSE "table").
    END METHOD.

    METHOD PRIVATE VOID UpdateFooter():

        DEFINE VARIABLE oView  AS TableView NO-UNDO.
        DEFINE VARIABLE cMarks AS CHARACTER NO-UNDO.

        oView = oApp:Monitor:View.
        /* Only what there is, so that it stands out */
        IF oView:WarningCount GT 0 THEN
            cMarks = STRING(oView:WarningCount) + (IF lNarrow THEN " warn" ELSE " warning").
        IF oView:CriticalCount GT 0 THEN
            cMarks = cMarks + (IF cMarks EQ "" THEN "" ELSE ", ") + STRING(oView:CriticalCount) + (IF lNarrow THEN " crit" ELSE " critical").
        ASSIGN
            oFooterText:Text        = SUBSTITUTE(IF lNarrow THEN "&1-&2 of &3" ELSE "Showing &1-&2 of &3 tables", oView:FirstRow, oView:LastRow, oView:RowCount)
                + (IF cMarks EQ "" THEN ""
                   ELSE (IF lNarrow THEN CHR(10) ELSE "     ") + cMarks)
            oPageText:Text          = SUBSTITUTE("&1 / &2", oView:PageNumber, oView:PageCount)
            oPageButtons[1]:Enabled = oView:PageNumber GT 1
            oPageButtons[2]:Enabled = oView:PageNumber GT 1
            oPageButtons[3]:Enabled = oView:PageNumber LT oView:PageCount
            oPageButtons[4]:Enabled = oView:PageNumber LT oView:PageCount.

    END METHOD.

    METHOD PRIVATE TableLayoutPanel CreateControls():

        DEFINE VARIABLE oBar     AS TableLayoutPanel NO-UNDO.
        DEFINE VARIABLE oSearchBox AS TableLayoutPanel NO-UNDO.
        DEFINE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oLabel   AS Label           NO-UNDO.
        DEFINE VARIABLE oRefresh AS Button          NO-UNDO.
        DEFINE VARIABLE oReset   AS Button          NO-UNDO.
        DEFINE VARIABLE oThresholds AS Button       NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER         NO-UNDO.

        ASSIGN
            oBar                         = NEW TableLayoutPanel()
            oBar:Dock                    = DockStyle:Top
            oBar:Height                  = 40
            oBar:ColumnCount             = 4
            oBar:Tag                     = BOX("bar")
            oBar:Padding                 = NEW Padding(6, 7, 1, 4)
            oButtons                     = oTheme:CreateStack(TRUE, "bar")
            oLabel                       = oTheme:CreateLabel("&Filter", "text")
            oLabel:UseMnemonic           = TRUE
            oLabel:Name                  = "search-label"
            oLabel:TextAlign             = System.Drawing.ContentAlignment:MiddleLeft
            oLabel:Margin                = NEW Padding(0, 0, 4, 0)
            oSearch                      = NEW TextBox()
            oSearch:Name                 = "search"
            oSearch:AccessibleName       = "Filter tables"
            oSearch:Font                 = oTheme:TextFont
            oSearch:BorderStyle          = BorderStyle:None
            oSearch:Tag                  = BOX("input")
            oSearch:Dock                 = DockStyle:Fill
            /* In the middle of the height. .NET does not centre it */
            oSearch:Margin               = NEW Padding(3, 2, 1, 0)
            oClearSearch                 = CreateClearButton()
            /* Looks like one field with the button in it */
            oSearchBox                   = NEW TableLayoutPanel()
            oSearchBox:ColumnCount       = 2
            oSearchBox:BorderStyle       = BorderStyle:FixedSingle
            oSearchBox:Tag               = BOX("input")
            oSearchBox:Dock              = DockStyle:Top
            oSearchBox:Margin            = NEW Padding(0, 0, 5, 0)
            oSessions                    = oTheme:CreateList("sessions", "Session", 200)
            /* The open list has room for user names and addresses */
            oSessions:DropDownWidth      = 280
            oSessions:Dock               = DockStyle:Top
            oSessions:Margin             = NEW Padding(0, 0, 5, 0)
            oWindows                     = oTheme:CreateList("windows", "Comparison window", 150)
            oIntervals                   = oTheme:CreateList("intervals", "Auto-refresh interval", 130)
            oHideInactive                = NEW CheckBox()
            oHideInactive:Name           = "hide-inactive"
            oHideInactive:Text           = "Hide &inactive"
            oHideInactive:AutoSize       = TRUE
            oHideInactive:Tag            = BOX("text")
            oHideInactive:Margin         = NEW Padding(0, 2, 12, 2)
            oRefresh                     = oTheme:CreateIconButton(59180, "Refresh (F5)", "refresh", "primary")
            oReset                       = CreateResetButton("reset")
            oExport                      = oTheme:CreateIconButton(59542, "Export as CSV", "export", "secondary")
            oOptions                     = oTheme:CreateStack(TRUE, "bar")
            oOptions:Dock                = DockStyle:Top
            oOptions:WrapContents        = TRUE
            oOptions:Padding             = NEW Padding(8, 0, 8, 4)
            oKeepOnTop                   = NEW CheckBox()
            oKeepOnTop:Name              = "keep-on-top"
            oKeepOnTop:Text              = "&Keep on top"
            oKeepOnTop:AutoSize          = TRUE
            oKeepOnTop:Tag               = BOX("text")
            oKeepOnTop:Margin            = NEW Padding(0, 2, 12, 2)
            oIndexActivity               = NEW CheckBox()
            oIndexActivity:Name          = "index-activity"
            oIndexActivity:Text          = "Inde&x activity"
            oIndexActivity:AutoSize      = TRUE
            oIndexActivity:Tag           = BOX("text")
            oIndexActivity:Margin        = NEW Padding(0, 2, 12, 2)
            oIndexActivity:Visible       = FALSE
            oThresholds                  = oTheme:CreateButton("T&hresholds...", "thresholds", "secondary")
            oThresholds:Padding          = NEW Padding(2, 0, 2, 0)
            /* As high as the lists beside it */
            oThresholds:Margin           = NEW Padding(0, 2, 6, 2)
            oThresholds:MinimumSize      = NEW System.Drawing.Size(80, oWindows:PreferredHeight)
            oThresholds:MaximumSize      = NEW System.Drawing.Size(1000, oWindows:PreferredHeight)
            /* A check box that looks like a button, so that screen readers say whether the options are open */
            oOptionsButton               = NEW CheckBox()
            oOptionsButton:Name          = "options"
            oOptionsButton:Appearance    = Appearance:Button
            oOptionsButton:FlatStyle     = FlatStyle:Flat
            oOptionsButton:TextAlign     = System.Drawing.ContentAlignment:MiddleCenter
            oOptionsButton:Margin        = NEW Padding(0, 0, 3, 0)
            oOptionsButton:Tag           = BOX("toggle").

        DO i = 1 TO NUM-ENTRIES(Preferences:ComparisonWindows):
            oWindows:Items:Add(Formatter:FormatWindow(ENTRY(i, Preferences:ComparisonWindows))).
        END.
        oIntervals:Items:Add("Auto-refresh off").
        DO i = 2 TO NUM-ENTRIES(Preferences:RefreshIntervals):
            oIntervals:Items:Add(SUBSTITUTE("Every &1 seconds", ENTRY(i, Preferences:RefreshIntervals))).
        END.

        /* The filter and the sessions share what the buttons leave */
        oBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(42))).
        oBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(58))).
        oBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oBar:Controls:Add(oLabel, 0, 0).
        oSearchBox:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oSearchBox:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        /* Otherwise the button would make the row higher than the field */
        oSearchBox:RowStyles:Add(NEW RowStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oSearchBox:Controls:Add(oSearch, 0, 0).
        oSearchBox:Controls:Add(oClearSearch, 1, 0).
        oBar:Controls:Add(oSearchBox, 1, 0).
        oBar:Controls:Add(oSessions, 2, 0).
        oBar:Controls:Add(oButtons, 3, 0).
        oButtons:Controls:Add(oRefresh).
        oButtons:Controls:Add(oReset).
        oButtons:Controls:Add(oExport).
        oButtons:Controls:Add(oOptionsButton).
        oOptions:Controls:Add(oWindows).
        oOptions:Controls:Add(oIntervals).
        oOptions:Controls:Add(oHideInactive).
        oOptions:Controls:Add(oIndexActivity).
        oOptions:Controls:Add(oKeepOnTop).
        oOptions:Controls:Add(oThresholds).
        CenterInRows(oOptions).

        oSearch:TextChanged:Subscribe(OnInput).
        oClearSearch:Click:Subscribe(OnInput).
        oSessions:SelectedIndexChanged:Subscribe(OnInput).
        oWindows:SelectedIndexChanged:Subscribe(OnInput).
        oIntervals:SelectedIndexChanged:Subscribe(OnInput).
        oHideInactive:CheckedChanged:Subscribe(OnInput).
        oKeepOnTop:CheckedChanged:Subscribe(OnInput).
        oIndexActivity:CheckedChanged:Subscribe(OnInput).
        oOptionsButton:CheckedChanged:Subscribe(OnInput).
        oRefresh:Click:Subscribe(OnInput).
        oReset:Click:Subscribe(OnInput).
        oExport:Click:Subscribe(OnInput).
        oThresholds:Click:Subscribe(OnInput).
        oTheme:SetIcon(oOptionsButton, 59136, "Options").
        oOptionsButton:Size = NEW System.Drawing.Size(32, 28).
        /* All as high as the list, because .NET takes its height from the font */
        ASSIGN
            oSearchBox:Height  = oSessions:PreferredHeight
            oLabel:MinimumSize = NEW System.Drawing.Size(0, oSessions:PreferredHeight).
        /* Wide enough for a text, if the font with the symbols is missing. With 0, .NET makes the row of buttons too narrow */
        DO i = 0 TO oButtons:Controls:Count - 1:
            ASSIGN
                oButtons:Controls[i]:MinimumSize = NEW System.Drawing.Size(32, oSessions:PreferredHeight)
                oButtons:Controls[i]:MaximumSize = NEW System.Drawing.Size(1000, oSessions:PreferredHeight).
        END.
        RETURN oBar.

    END METHOD.

    /* .NET puts a control without an anchor in the middle of the height of its row */
    METHOD PRIVATE VOID CenterInRows ( INPUT poStack AS FlowLayoutPanel ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 0 TO poStack:Controls:Count - 1:
            poStack:Controls[i]:Anchor = AnchorStyles:None.
        END.
    END METHOD.

    /* Only there while there is a text. As in browsers, the Tab key skips it */
    METHOD PRIVATE Button CreateClearButton():
        DEFINE VARIABLE oButton AS Button NO-UNDO.
        oButton = oTheme:CreateIconButton(59153, "Clear filter", "clear-search", "input").
        ASSIGN
            oButton:AutoSize    = FALSE
            oButton:MinimumSize = NEW System.Drawing.Size(0, 0)
            oButton:Size        = NEW System.Drawing.Size(22, 20)
            oButton:Margin      = NEW Padding(0)
            oButton:Dock        = DockStyle:Fill
            oButton:TabStop     = FALSE
            oButton:Visible     = FALSE.
        oButton:FlatAppearance:BorderSize = 0.
        RETURN oButton.
    END METHOD.

    METHOD PRIVATE VOID CreateSlimBar():

        DEFINE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oRefresh AS Button          NO-UNDO.
        DEFINE VARIABLE oReset   AS Button          NO-UNDO.
        DEFINE VARIABLE oShowAll AS Button          NO-UNDO.

        ASSIGN
            oSlimBar              = NEW TableLayoutPanel()
            oSlimBar:Dock         = DockStyle:Top
            oSlimBar:Height       = 36
            oSlimBar:ColumnCount  = 2
            oSlimBar:Padding      = NEW Padding(6, 3, 4, 3)
            oSlimBar:Tag          = BOX("bar")
            oSlimBar:Visible      = FALSE
            oSlimText             = oTheme:CreateLabel("", "text")
            oSlimText:Name        = "slim"
            oSlimText:AutoSize    = FALSE
            /* A long name must not push the button out */
            oSlimText:AutoEllipsis = TRUE
            /* Not docked, because .NET would then give it its first size for a moment at every new text, and it would flicker */
            oSlimText:Anchor      = CAST(Progress.Util.EnumHelper:Or(
                                        Progress.Util.EnumHelper:Or(AnchorStyles:Top, AnchorStyles:Bottom),
                                        Progress.Util.EnumHelper:Or(AnchorStyles:Left, AnchorStyles:Right)), AnchorStyles)
            oSlimText:Margin      = NEW Padding(0)
            oSlimText:TextAlign   = System.Drawing.ContentAlignment:MiddleLeft
            oButtons              = oTheme:CreateStack(TRUE, "bar")
            oRefresh              = oTheme:CreateIconButton(59180, "Refresh (F5)", "slim-refresh", "secondary")
            oReset                = CreateResetButton("slim-reset")
            oSlimExport           = oTheme:CreateIconButton(59542, "Export as CSV", "slim-export", "secondary")
            oShowAll              = oTheme:CreateIconButton(59199, "Show all (F11)", "show-all", "secondary")
            oShowAll:Margin       = NEW Padding(0).
        oSlimBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oSlimBar:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oSlimBar:Controls:Add(oSlimText, 0, 0).
        oButtons:Controls:Add(oRefresh).
        oButtons:Controls:Add(oReset).
        oButtons:Controls:Add(oSlimExport).
        oButtons:Controls:Add(oShowAll).
        oSlimBar:Controls:Add(oButtons, 1, 0).
        oRefresh:Click:Subscribe(OnInput).
        oReset:Click:Subscribe(OnInput).
        oSlimExport:Click:Subscribe(OnInput).
        oShowAll:Click:Subscribe(OnInput).
    END METHOD.

    /* The sign on the zero key of a scale, because that is what it does. The font with the symbols has nothing like it */
    METHOD PRIVATE Button CreateResetButton ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oButton AS Button NO-UNDO.
        oButton = oTheme:CreateIconButton(0, "Reset: set to zero and count from now", pcName, "secondary").
        ASSIGN
            oButton:AutoSize = FALSE
            oButton:Size = NEW System.Drawing.Size(38, 28)
            oButton:Font = oTheme:SmallStrongFont
            oButton:Text = ">0<".
        RETURN oButton.
    END METHOD.

    METHOD PRIVATE VOID CreateTotals():

        DEFINE VARIABLE oCard   AS Panel     NO-UNDO.
        DEFINE VARIABLE oStripe AS Panel     NO-UNDO.
        DEFINE VARIABLE oTitle  AS Label     NO-UNDO.
        DEFINE VARIABLE cMetric AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.

        ASSIGN
            oTotals             = NEW TableLayoutPanel()
            oTotals:Dock        = DockStyle:Top
            oTotals:Height      = 64
            oTotals:ColumnCount = 4
            oTotals:Tag         = BOX("border").
        DO i = 1 TO 4:
            ASSIGN
                cMetric                  = ENTRY(i, TableMarks:Metrics)
                oCard                    = NEW Panel()
                oCard:Dock               = DockStyle:Fill
                oCard:Margin             = NEW Padding(0, 0, (IF i EQ 4 THEN 0 ELSE 1), 1)
                oCard:Tag                = BOX("surface")
                oStripe                  = NEW Panel()
                oStripe:Dock             = DockStyle:Top
                oStripe:Height           = 3
                oStripe:Tag              = BOX("bar-" + cMetric)
                oTitle                   = oTheme:CreateLabel(CAPS(SUBSTRING(cMetric, 1, 1)) + SUBSTRING(cMetric, 2), "muted")
                oTitle:Location          = NEW System.Drawing.Point(10, 10)
                oTotalLabels[i]          = oTheme:CreateLabel("...", cMetric)
                oTotalLabels[i]:Name     = "total-" + cMetric
                oTotalLabels[i]:Location = NEW System.Drawing.Point(8, 30).
            oCard:Controls:Add(oStripe).
            oCard:Controls:Add(oTitle).
            oCard:Controls:Add(oTotalLabels[i]).
            oTotals:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(25))).
            oTotals:Controls:Add(oCard, i - 1, 0).
        END.

    END METHOD.

    METHOD PRIVATE VOID CreateGrid():

        DEFINE VARIABLE oColumn AS DataGridViewColumn NO-UNDO.
        DEFINE VARIABLE cName   AS CHARACTER          NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER            NO-UNDO.

        ASSIGN
            oGrid                             = NEW DataGridView()
            oGrid:Name                        = "tables"
            oGrid:AccessibleName              = "Table activity"
            oGrid:Dock                        = DockStyle:Fill
            oGrid:Font                        = oTheme:FixedFont
            oGrid:ReadOnly                    = TRUE
            oGrid:MultiSelect                 = FALSE
            oGrid:AllowUserToAddRows          = FALSE
            oGrid:AllowUserToDeleteRows       = FALSE
            oGrid:AllowUserToResizeRows       = FALSE
            oGrid:RowHeadersVisible           = FALSE
            oGrid:EnableHeadersVisualStyles   = FALSE
            oGrid:BorderStyle                 = BorderStyle:None
            oGrid:CellBorderStyle             = DataGridViewCellBorderStyle:SingleHorizontal
            oGrid:ColumnHeadersBorderStyle    = DataGridViewHeaderBorderStyle:Single
            oGrid:ColumnHeadersHeightSizeMode = DataGridViewColumnHeadersHeightSizeMode:DisableResizing
            oGrid:ColumnHeadersHeight         = 30
            oGrid:SelectionMode               = DataGridViewSelectionMode:FullRowSelect
            oGrid:AutoSizeColumnsMode         = DataGridViewAutoSizeColumnsMode:Fill
            oGrid:RowTemplate:Height          = 25
            /* Tab leaves the grid instead of going through every cell */
            oGrid:StandardTab                 = TRUE.
        oGrid:ColumnHeadersDefaultCellStyle:Font = oTheme:StrongFont.

        DO i = 1 TO NUM-ENTRIES(ColumnNames):
            cName = ENTRY(i, ColumnNames).
            IF cName EQ "pin" THEN
                ASSIGN
                    oColumn              = NEW DataGridViewCheckBoxColumn()
                    oColumn:HeaderText   = "Pin"
                    oColumn:ToolTipText  = "Keeps a table on top. Click, or press the space bar in its row."
                    oColumn:AutoSizeMode = DataGridViewAutoSizeColumnMode:None
                    oColumn:Width        = 44.
            ELSE
                ASSIGN
                    oColumn             = NEW DataGridViewTextBoxColumn()
                    oColumn:HeaderText  = (IF cName EQ "table_name" THEN "Table" ELSE CAPS(SUBSTRING(cName, 1, 1)) + SUBSTRING(cName, 2))
                    oColumn:ToolTipText = "Click to sort. F3 sorts by the current column."
                    oColumn:AutoSizeMode = (IF cName EQ "table_name" THEN DataGridViewAutoSizeColumnMode:Fill ELSE DataGridViewAutoSizeColumnMode:None).
            ASSIGN
                oColumn:Name     = cName
                /* The app sorts and draws the arrow itself */
                oColumn:SortMode = DataGridViewColumnSortMode:NotSortable.
            IF i GT 2 THEN
                ASSIGN
                    oColumn:DefaultCellStyle:Alignment            = DataGridViewContentAlignment:MiddleRight
                    oColumn:HeaderCell:Style:Alignment            = DataGridViewContentAlignment:MiddleRight.
            oGrid:Columns:Add(oColumn).
        END.

        oGrid:ColumnHeaderMouseClick:Subscribe(OnHeaderClick).
        oGrid:CellClick:Subscribe(OnCellClick).
        oGrid:KeyDown:Subscribe(OnGridKey).
        oGrid:SizeChanged:Subscribe(OnGridResized).
        oGrid:Paint:Subscribe(OnGridPaint).
        /* Otherwise the rows appear one by one in a slow session. .NET does not let others set it directly */
        oGrid:GetType():GetProperty("DoubleBuffered",
            CAST(Progress.Util.EnumHelper:Or(BindingFlags:Instance, BindingFlags:NonPublic), BindingFlags)):SetValue(oGrid, BOX(TRUE)).

    END METHOD.

    METHOD PRIVATE VOID CreateFooter():

        DEFINE VARIABLE oRight AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oLabel AS Label           NO-UNDO.
        DEFINE VARIABLE cTexts AS CHARACTER       NO-UNDO INITIAL "<<,<,>,>>".
        DEFINE VARIABLE cNames AS CHARACTER       NO-UNDO INITIAL "First page,Previous page,Next page,Last page".
        DEFINE VARIABLE i      AS INTEGER         NO-UNDO.

        ASSIGN
            oFooter              = NEW TableLayoutPanel()
            oFooter:Dock         = DockStyle:Bottom
            oFooter:Height       = 44
            oFooter:ColumnCount  = 2
            oFooter:Padding      = NEW Padding(10, 5, 8, 5)
            oFooter:Tag          = BOX("bar")
            oFooterText          = oTheme:CreateLabel("", "muted")
            oFooterText:Name     = "footer"
            oFooterText:Anchor   = AnchorStyles:Left
            oFooterText:Margin   = NEW Padding(0)
            /* .NET makes labels higher than their text, and would write it at the top */
            oFooterText:TextAlign = System.Drawing.ContentAlignment:MiddleLeft
            oRight               = oTheme:CreateStack(TRUE, "bar")
            oRight:Anchor        = AnchorStyles:Right
            oLabel               = oTheme:CreateLabel("Rows", "muted")
            oLabel:Name          = "page-sizes-label"
            oLabel:TextAlign     = System.Drawing.ContentAlignment:MiddleLeft
            oLabel:Margin        = NEW Padding(0, 0, 4, 0)
            oPageSizes           = oTheme:CreateList("page-sizes", "Rows per page", 60)
            oPageText            = oTheme:CreateLabel("", "muted")
            oPageText:Name       = "page"
            oPageText:TextAlign  = System.Drawing.ContentAlignment:MiddleLeft
            oPageText:Margin     = NEW Padding(4, 0, 0, 0).
        oFooter:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oFooter:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).

        DO i = 1 TO NUM-ENTRIES(Preferences:PageSizes):
            oPageSizes:Items:Add(ENTRY(i, Preferences:PageSizes)).
        END.
        oRight:Controls:Add(oLabel).
        oRight:Controls:Add(oPageSizes).
        DO i = 1 TO 4:
            ASSIGN
                oPageButtons[i]                = oTheme:CreateButton(ENTRY(i, cTexts), "page-" + STRING(i), "secondary")
                oPageButtons[i]:AccessibleName = ENTRY(i, cNames)
                oPageButtons[i]:MinimumSize    = NEW System.Drawing.Size(30, oPageSizes:PreferredHeight)
                oPageButtons[i]:MaximumSize    = NEW System.Drawing.Size(1000, oPageSizes:PreferredHeight)
                oPageButtons[i]:Margin         = NEW Padding(0, 0, 3, 0)
                oPageButtons[i]:Padding        = NEW Padding(0).
            oPageButtons[i]:Click:Subscribe(OnInput).
            oRight:Controls:Add(oPageButtons[i]).
        END.
        oRight:Controls:Add(oPageText).
        CenterInRows(oRight).
        oFooter:Controls:Add(oFooterText, 0, 0).
        oFooter:Controls:Add(oRight, 1, 0).
        oPageSizes:SelectedIndexChanged:Subscribe(OnInput).

    END METHOD.

    METHOD PRIVATE VOID OnChanged():
        UpdateScreen().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnTick ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        DEFINE VARIABLE dtNow AS DATETIME NO-UNDO.
        dtNow = NOW.
        oApp:Monitor:Tick(dtNow).
        CATCH oError AS Progress.Lang.Error:
            oTimer:Stop().
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnInput ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):

        DEFINE VARIABLE oMonitor AS Monitor NO-UNDO.

        IF lUpdating THEN RETURN.
        oMonitor = oApp:Monitor.
        CASE CAST(poSender, Control):Name:
            WHEN "refresh" OR WHEN "slim-refresh" THEN oMonitor:RefreshNow().
            WHEN "reset" OR WHEN "slim-reset"     THEN oMonitor:ResetBaseline().
            WHEN "export" OR WHEN "slim-export"   THEN ExportRows().
            WHEN "sessions"      THEN oMonitor:ChooseSession(IF oSessions:SelectedIndex LE 0 THEN ? ELSE INT64(ENTRY(oSessions:SelectedIndex + 1, cSessionIds))).
            WHEN "windows"       THEN oMonitor:ChooseWindow(ENTRY(oWindows:SelectedIndex + 1, Preferences:ComparisonWindows)).
            WHEN "intervals"     THEN oMonitor:ChooseRefreshInterval(INTEGER(ENTRY(oIntervals:SelectedIndex + 1, Preferences:RefreshIntervals))).
            WHEN "hide-inactive" THEN oMonitor:HideInactive(oHideInactive:Checked).
            WHEN "index-activity" THEN oMonitor:ChooseIndexActivity(oIndexActivity:Checked).
            WHEN "options"       THEN ShowParts().
            WHEN "thresholds"    THEN EditThresholds().
            WHEN "show-all"      THEN SetTableOnly(FALSE).
            WHEN "keep-on-top"   THEN DO:
                oApp:Preferences:SetKeepOnTop(oKeepOnTop:Checked).
                WindowOptionChanged:Publish().
            END.
            WHEN "search"        THEN DO:
                oClearSearch:Visible = oSearch:Text NE "".
                oMonitor:View:SetSearchTerm(oSearch:Text).
                oMonitor:UpdateView().
            END.
            WHEN "clear-search"  THEN DO:
                /* First, because the button that has the focus now will be hidden */
                oSearch:Select().
                oSearch:Text = "".
            END.
            WHEN "page-sizes"    THEN DO:
                oApp:Preferences:SetPageSize(INTEGER(ENTRY(oPageSizes:SelectedIndex + 1, Preferences:PageSizes))).
                GoToPage(1).
            END.
            WHEN "page-1"        THEN GoToPage(1).
            WHEN "page-2"        THEN GoToPage(oMonitor:View:PageNumber - 1).
            WHEN "page-3"        THEN GoToPage(oMonitor:View:PageNumber + 1).
            WHEN "page-4"        THEN GoToPage(oMonitor:View:PageCount).
        END CASE.

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    METHOD PRIVATE VOID EditThresholds():
        DEFINE VARIABLE oDialog AS ThresholdDialog NO-UNDO.
        DEFINE VARIABLE oWindow AS Form            NO-UNDO.
        ASSIGN
            oDialog = NEW ThresholdDialog(oApp, oTheme)
            oWindow = THIS-OBJECT:FindForm().
        WAIT-FOR oDialog:ShowDialog(oWindow).
        FINALLY:
            IF VALID-OBJECT(oDialog) THEN oDialog:Dispose().
        END FINALLY.
    END METHOD.

    METHOD PRIVATE VOID ExportRows():

        DEFINE VARIABLE oDialog AS SaveFileDialog NO-UNDO.
        DEFINE VARIABLE oResult AS DialogResult   NO-UNDO.
        DEFINE VARIABLE oWindow AS Form           NO-UNDO.
        DEFINE VARIABLE lcCsv   AS LONGCHAR       NO-UNDO.
        DEFINE VARIABLE cFile   AS CHARACTER      NO-UNDO.

        /* What is shown now, not what a refresh brings while the dialog is open */
        FIX-CODEPAGE(lcCsv) = "UTF-8".
        ASSIGN
            lcCsv                    = oApp:Monitor:BuildCsv()
            oWindow                  = THIS-OBJECT:FindForm()
            oDialog                  = NEW SaveFileDialog()
            oDialog:Title            = "Export as CSV"
            oDialog:FileName         = oApp:Monitor:BuildExportName()
            oDialog:Filter           = "CSV files (*.csv)|*.csv|All files (*.*)|*.*"
            oDialog:DefaultExt       = "csv"
            /* Otherwise the dialog changes the current folder, where the app finds its classes */
            oDialog:RestoreDirectory = TRUE.
        WAIT-FOR oDialog:ShowDialog(oWindow) SET oResult.
        IF oResult NE DialogResult:OK THEN RETURN.

        cFile = oDialog:FileName.
        COPY-LOB FROM lcCsv TO FILE cFile NO-CONVERT NO-ERROR.
        IF ERROR-STATUS:ERROR OR ERROR-STATUS:NUM-MESSAGES GT 0 THEN
            MessageBox:Show(oWindow, SUBSTITUTE("The file could not be saved. It may be open in another program.&1&1&2", CHR(10), cFile),
                "Export as CSV", MessageBoxButtons:OK, MessageBoxIcon:Warning).

        FINALLY:
            IF VALID-OBJECT(oDialog) THEN oDialog:Dispose().
        END FINALLY.

    END METHOD.

    METHOD PRIVATE VOID GoToPage ( INPUT piPage AS INTEGER ):
        oApp:Monitor:View:GoToPage(piPage).
        oApp:Monitor:UpdateView().
    END METHOD.

    METHOD PRIVATE VOID OnHeaderClick ( INPUT poSender AS System.Object, INPUT poArgs AS DataGridViewCellMouseEventArgs ):
        SortBy(poArgs:ColumnIndex).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnCellClick ( INPUT poSender AS System.Object, INPUT poArgs AS DataGridViewCellEventArgs ):
        IF poArgs:RowIndex GE 0 THEN DO:
            IF poArgs:ColumnIndex EQ 0 THEN TogglePin(poArgs:RowIndex).
            ELSE IF poArgs:ColumnIndex EQ 1 THEN ToggleSection(poArgs:RowIndex).
        END.
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    /* The tick boxes of .NET are always light. Rows of indexes have none, and their texts are wider than a column */
    METHOD PRIVATE VOID OnCellPainting ( INPUT poSender AS System.Object, INPUT poArgs AS DataGridViewCellPaintingEventArgs ):

        DEFINE VARIABLE cKind AS CHARACTER NO-UNDO.

        IF poArgs:RowIndex LT 0 THEN RETURN.
        cKind = GetRowKind(poArgs:RowIndex).
        IF poArgs:ColumnIndex EQ 0 AND cKind EQ "table" THEN DO:
            IF NOT oTheme:IsDark THEN RETURN.
            poArgs:PaintBackground(poArgs:CellBounds, TRUE).
            oTheme:PaintBox(poArgs:Graphics, poArgs:CellBounds, VALID-OBJECT(poArgs:Value) AND LOGICAL(UNBOX(poArgs:Value))).
        END.
        ELSE IF poArgs:ColumnIndex EQ 0 OR (cKind EQ "note") OR (cKind EQ "index" AND poArgs:ColumnIndex GT 2 AND NOT lNarrow) THEN
            /* Without the content, which OnRowPainted writes */
            poArgs:Paint(poArgs:CellBounds, CAST(Progress.Util.EnumHelper:Or(
                Progress.Util.EnumHelper:Or(DataGridViewPaintParts:Background, DataGridViewPaintParts:SelectionBackground),
                DataGridViewPaintParts:Border), DataGridViewPaintParts)).
        ELSE
            RETURN.
        poArgs:Handled = TRUE.

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    /* What goes beyond one cell: the notes, the fields of an index, and the chevron of a table */
    METHOD PRIVATE VOID OnRowPainted ( INPUT poSender AS System.Object, INPUT poArgs AS DataGridViewRowPostPaintEventArgs ):

        DEFINE VARIABLE oFirst AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE cKind  AS CHARACTER                NO-UNDO.

        cKind = GetRowKind(poArgs:RowIndex).
        IF cKind EQ "table" THEN DO:
            oFirst = oGrid:GetCellDisplayRectangle(1, poArgs:RowIndex, FALSE).
            IF oFirst:Width GT 0 THEN
                oTheme:PaintChevron(poArgs:Graphics, oFirst:Left + 4, oFirst:Top + INTEGER(TRUNCATE(oFirst:Height / 2, 0)),
                    oApp:Monitor:IsSectionOpen(STRING(UNBOX(oGrid:Rows[poArgs:RowIndex]:Cells[1]:Value)))).
        END.
        ELSE IF cKind EQ "note" THEN
            PaintAcross(poArgs:Graphics, poArgs:RowIndex, 1, (IF lNarrow THEN 16 ELSE 22)).
        ELSE IF NOT lNarrow THEN
            /* Apart from the reads, which end right where this starts */
            PaintAcross(poArgs:Graphics, poArgs:RowIndex, 3, 12).

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    /* The text of a cell over it and all columns to its right */
    METHOD PRIVATE VOID PaintAcross
        ( INPUT poGraphics AS System.Drawing.Graphics,
          INPUT piRow      AS INTEGER,
          INPUT piColumn   AS INTEGER,
          INPUT piIndent   AS INTEGER ):

        DEFINE VARIABLE oFrom AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE oTo   AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE oArea AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE oCell AS DataGridViewCell         NO-UNDO.

        ASSIGN
            oFrom = oGrid:GetCellDisplayRectangle(piColumn, piRow, FALSE)
            oTo   = oGrid:GetCellDisplayRectangle(6, piRow, FALSE)
            oCell = oGrid:Rows[piRow]:Cells[piColumn].
        IF oFrom:Width EQ 0 OR oTo:Width EQ 0 THEN RETURN.
        oArea = NEW System.Drawing.Rectangle(oFrom:Left + piIndent, oFrom:Top, oTo:Right - oFrom:Left - piIndent - 4, oFrom:Height - 1).
        TextRenderer:DrawText(poGraphics, STRING(UNBOX(oCell:Value)), oGrid:Font, oArea,
            (IF piColumn EQ 1 THEN oTheme:GetColor("muted") ELSE oTheme:GetColor("text")),
            CAST(Progress.Util.EnumHelper:Or(Progress.Util.EnumHelper:Or(TextFormatFlags:VerticalCenter, TextFormatFlags:EndEllipsis),
                TextFormatFlags:NoPrefix), TextFormatFlags)).

    END METHOD.

    METHOD PRIVATE VOID OnGridKey ( INPUT poSender AS System.Object, INPUT poArgs AS KeyEventArgs ):
        IF NOT VALID-OBJECT(oGrid:CurrentCell) THEN RETURN.
        CASE poArgs:KeyCode:
            WHEN Keys:Space THEN DO:
                ASSIGN
                    poArgs:Handled          = TRUE
                    /* The check box would react to it a second time */
                    poArgs:SuppressKeyPress = TRUE.
                TogglePin(oGrid:CurrentCell:RowIndex).
            END.
            WHEN Keys:Enter THEN
                IF oApp:Monitor:IndexActivity THEN DO:
                    ASSIGN
                        poArgs:Handled          = TRUE
                        poArgs:SuppressKeyPress = TRUE.
                    ToggleSection(oGrid:CurrentCell:RowIndex).
                END.
            WHEN Keys:F3 THEN DO:
                poArgs:Handled = TRUE.
                SortBy(oGrid:CurrentCell:ColumnIndex).
            END.
        END CASE.
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID SortBy ( INPUT piColumn AS INTEGER ):
        /* Pinned tables are on top in any order */
        IF piColumn EQ 0 THEN RETURN.
        oApp:Monitor:View:ChooseSortColumn(ENTRY(piColumn + 1, ColumnNames)).
        oApp:Monitor:UpdateView().
    END METHOD.

    METHOD PRIVATE VOID TogglePin ( INPUT piRow AS INTEGER ):
        DEFINE VARIABLE cTable AS CHARACTER NO-UNDO.
        /* Indexes have no pins */
        IF GetRowKind(piRow) NE "table" THEN RETURN.
        cTable = UNBOX(oGrid:Rows[piRow]:Cells[1]:Value).
        oApp:Marks:TogglePin(cTable).
        oApp:Monitor:UpdateView().
    END METHOD.

    METHOD PRIVATE VOID ToggleSection ( INPUT piRow AS INTEGER ):
        DEFINE VARIABLE cTable AS CHARACTER NO-UNDO.
        IF NOT oApp:Monitor:IndexActivity OR GetRowKind(piRow) NE "table" THEN RETURN.
        cTable = UNBOX(oGrid:Rows[piRow]:Cells[1]:Value).
        oApp:Monitor:ToggleSection(cTable).
        Announcer:Announce(THIS-OBJECT, SUBSTITUTE("Indexes of &1 &2", cTable,
            (IF oApp:Monitor:IsSectionOpen(cTable) THEN "shown" ELSE "hidden")), FALSE).
    END METHOD.

END CLASS.
