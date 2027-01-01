/* The window: a header, the tabs and the current screen */

USING Progress.Json.ObjectModel.JsonObject.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.MainForm INHERITS Progress.Windows.Form:

    DEFINE PRIVATE VARIABLE oApp         AS App             NO-UNDO.
    DEFINE PRIVATE VARIABLE oTheme       AS Theme           NO-UNDO.
    DEFINE PRIVATE VARIABLE oStatus      AS Label           NO-UNDO.
    DEFINE PRIVATE VARIABLE oThemeButton AS Button          NO-UNDO.
    DEFINE PRIVATE VARIABLE oTabs        AS FlowLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oSaveWarning AS MessageBar      NO-UNDO.
    DEFINE PRIVATE VARIABLE oServers     AS ServersScreen   NO-UNDO.
    DEFINE PRIVATE VARIABLE oDatabases   AS DatabasesScreen NO-UNDO.
    DEFINE PRIVATE VARIABLE oMonitor     AS MonitorScreen   NO-UNDO.
    DEFINE PRIVATE VARIABLE cShown       AS CHARACTER       NO-UNDO.
    DEFINE PRIVATE VARIABLE cTitle       AS CHARACTER       NO-UNDO.
    DEFINE PRIVATE VARIABLE oHeader      AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oLogo        AS PictureBox      NO-UNDO.
    DEFINE PRIVATE VARIABLE oBrand       AS Label           NO-UNDO.
    DEFINE PRIVATE VARIABLE oTableOnly   AS Button          NO-UNDO.
    DEFINE PRIVATE VARIABLE oOrder       AS Control         NO-UNDO EXTENT.
    /* ? until the window has a size */
    DEFINE PRIVATE VARIABLE lNarrow      AS LOGICAL         NO-UNDO INITIAL ?.

    /* Is put back when the window is gone. Only for a window that start.p does not wait for */
    DEFINE PUBLIC PROPERTY HostSession AS HostSession NO-UNDO GET. SET.

    CONSTRUCTOR PUBLIC MainForm ( INPUT poApp AS App ):

        DEFINE VARIABLE oContents AS Panel NO-UNDO.

        SUPER().
        ErrorBox:Load().
        ASSIGN
            oApp                      = poApp
            oTheme                    = NEW Theme(oApp:Preferences)
            cTitle                    = TRIM("TableScope " + oApp:Version)
            THIS-OBJECT:Font          = oTheme:TextFont
            THIS-OBJECT:MinimumSize   = NEW System.Drawing.Size(420, 360)
            THIS-OBJECT:StartPosition = FormStartPosition:Manual
            THIS-OBJECT:TopMost       = oApp:Preferences:KeepOnTop
            THIS-OBJECT:Tag           = BOX("background")
            THIS-OBJECT:KeyPreview    = TRUE
            oContents                 = NEW Panel()
            oContents:Dock            = DockStyle:Fill
            oSaveWarning              = NEW MessageBar(oTheme)
            oServers                  = NEW ServersScreen(oApp, oTheme)
            oDatabases                = NEW DatabasesScreen(oApp, oTheme)
            oMonitor                  = NEW MonitorScreen(oApp, oTheme)
            oServers:Dock             = DockStyle:Fill
            oDatabases:Dock           = DockStyle:Fill
            oMonitor:Dock             = DockStyle:Fill
            oDatabases:Visible        = FALSE
            oMonitor:Visible          = FALSE.
        SetIcon().
        oTheme:PrepareWindow(THIS-OBJECT).

        oContents:Controls:Add(oServers).
        oContents:Controls:Add(oDatabases).
        oContents:Controls:Add(oMonitor).
        /* The last one added is docked first */
        THIS-OBJECT:Controls:Add(oContents).
        THIS-OBJECT:Controls:Add(oSaveWarning).
        THIS-OBJECT:Controls:Add(CreateTabs()).
        THIS-OBJECT:Controls:Add(CreateHeader()).
        Theme:OrderTabs(THIS-OBJECT).
        oOrder = Theme:GetOrder(THIS-OBJECT).

        oSaveWarning:SecondChosen:Subscribe(OnDismissSaveWarning).
        oApp:Connector:Changed:Subscribe(OnChanged).
        oApp:Monitor:Changed:Subscribe(OnMonitorChanged).
        oMonitor:WindowOptionChanged:Subscribe(OnWindowOption).
        THIS-OBJECT:Disposed:Subscribe(OnDisposed).
        PlaceWindow().
        FitWidth().
        UpdateWindow().
        oTheme:PaintAll(THIS-OBJECT).

    END CONSTRUCTOR.

    /* The window is there already, so a slow server never leaves the user without one */
    METHOD OVERRIDE PROTECTED VOID OnShown ( INPUT poArgs AS System.EventArgs ):
        SUPER:OnShown(poArgs).
        oApp:Connector:Start(oApp:Connections:GetNames() NE "").
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    /* Where it was the last time. The first time, a strip at the right side of the screen, next to the app that is watched */
    METHOD PRIVATE VOID PlaceWindow():

        DEFINE VARIABLE oPlace AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE cPlace AS CHARACTER                NO-UNDO.
        DEFINE VARIABLE iGap   AS INTEGER                  NO-UNDO.

        cPlace = oApp:Preferences:WindowPlace.
        IF cPlace NE "" THEN DO:
            oPlace = NEW System.Drawing.Rectangle(INTEGER(ENTRY(1, cPlace)), INTEGER(ENTRY(2, cPlace)),
                INTEGER(ENTRY(3, cPlace)), INTEGER(ENTRY(4, cPlace))).
            /* That screen may be gone */
            IF IsOnScreen(oPlace) THEN DO:
                THIS-OBJECT:Bounds = oPlace.
                RETURN.
            END.
        END.
        /* The size includes borders at the left, right and bottom. Windows shows only one pixel of them, so the rest would be a gap */
        ASSIGN
            oPlace = Screen:PrimaryScreen:WorkingArea
            iGap   = MAXIMUM(0, INTEGER(TRUNCATE((THIS-OBJECT:Width - THIS-OBJECT:ClientSize:Width) / 2, 0)) - 1).
        THIS-OBJECT:Bounds = NEW System.Drawing.Rectangle(oPlace:Right - 460 + iGap, oPlace:Top, 460, oPlace:Height + iGap).

    END METHOD.

    /* Enough of the title bar has to be there to move the window */
    METHOD PRIVATE LOGICAL IsOnScreen ( INPUT poPlace AS System.Drawing.Rectangle ):
        DEFINE VARIABLE oShared AS System.Drawing.Rectangle NO-UNDO.
        oShared = System.Drawing.Rectangle:Intersect(Screen:GetWorkingArea(poPlace),
            NEW System.Drawing.Rectangle(poPlace:X, poPlace:Y, poPlace:Width, 30)).
        RETURN oShared:Width GE 100 AND oShared:Height GE 20.
    END METHOD.

    METHOD OVERRIDE PROTECTED VOID OnFormClosing ( INPUT poArgs AS FormClosingEventArgs ):
        DEFINE VARIABLE oPlace AS System.Drawing.Rectangle NO-UNDO.
        /* The size to return to, if it is maximized or minimized now */
        oPlace = (IF THIS-OBJECT:WindowState EQ FormWindowState:Normal THEN THIS-OBJECT:Bounds ELSE THIS-OBJECT:RestoreBounds).
        oApp:Preferences:SetWindowPlace(SUBSTITUTE("&1,&2,&3,&4", oPlace:X, oPlace:Y, oPlace:Width, oPlace:Height)).
        SUPER:OnFormClosing(poArgs).
    END METHOD.

    METHOD OVERRIDE PROTECTED VOID OnSizeChanged ( INPUT poArgs AS System.EventArgs ):
        SUPER:OnSizeChanged(poArgs).
        /* Also comes before the window is complete, and when it is minimized */
        IF lNarrow NE ? AND THIS-OBJECT:WindowState NE FormWindowState:Minimized THEN FitWidth().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID FitWidth():

        DEFINE VARIABLE lNew AS LOGICAL NO-UNDO.

        lNew = THIS-OBJECT:ClientSize:Width LT 760.
        IF lNew EQ lNarrow THEN RETURN.
        ASSIGN
            lNarrow        = lNew
            oBrand:Visible = NOT lNarrow
            oLogo:Size     = (IF lNarrow THEN NEW System.Drawing.Size(28, 28) ELSE NEW System.Drawing.Size(48, 48))
            oHeader:Height = (IF lNarrow THEN 38 ELSE 60)
            oHeader:Padding = (IF lNarrow THEN NEW Padding(6, 3, 4, 3) ELSE NEW Padding(8, 3, 4, 3)).
        oServers:SetNarrow(lNarrow).
        oMonitor:SetNarrow(lNarrow).
        UpdateStatus().

    END METHOD.

    METHOD PRIVATE VOID OnWindowOption():
        THIS-OBJECT:TopMost = oApp:Preferences:KeepOnTop.
        ShowParts().
    END METHOD.

    /* The other screens always have the header and the tabs */
    METHOD PRIVATE VOID ShowParts():
        DEFINE VARIABLE lAll AS LOGICAL NO-UNDO.
        lAll = NOT (oApp:Preferences:TableOnly AND oApp:Connector:Screen EQ "monitor").
        ASSIGN
            oHeader:Visible = lAll
            oTabs:Visible   = lAll
            oTableOnly:Visible = oApp:Connector:Screen EQ "monitor".
        Theme:KeepOrder(THIS-OBJECT, oOrder).
    END METHOD.

    METHOD PRIVATE Panel CreateHeader():

        DEFINE VARIABLE oTexts  AS FlowLayoutPanel  NO-UNDO.
        DEFINE VARIABLE cLogo   AS CHARACTER        NO-UNDO.

        ASSIGN
            oHeader             = NEW TableLayoutPanel()
            oHeader:Dock        = DockStyle:Top
            oHeader:Height      = 64
            oHeader:ColumnCount = 4
            oHeader:Tag         = BOX("header")
            oLogo               = NEW PictureBox()
            oLogo:Size          = NEW System.Drawing.Size(48, 48)
            oLogo:SizeMode      = PictureBoxSizeMode:Zoom
            oLogo:Margin        = NEW Padding(0, 0, 8, 0)
            cLogo               = FindImage("logo.png").
        IF cLogo NE ? THEN oLogo:Image = System.Drawing.Image:FromFile(cLogo).
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).

        ASSIGN
            oTexts  = oTheme:CreateStack(FALSE, "header")
            oBrand  = oTheme:CreateLabel("TABLESCOPE", "header-brand")
            oTexts:Anchor = AnchorStyles:Left
            oStatus = oTheme:CreateLabel("", "header-text").
        oTexts:Controls:Add(oBrand).
        oTexts:Controls:Add(oStatus).

        ASSIGN
            oThemeButton        = oTheme:CreateIconButton(59144, "Dark mode", "theme", "header-button")
            oThemeButton:Anchor = CAST(Progress.Util.EnumHelper:Or(AnchorStyles:Top, AnchorStyles:Right), AnchorStyles)
            /* In the corner, where the table alone has the button that brings everything back. So a second click undoes the first */
            oTableOnly          = oTheme:CreateIconButton(59200, "Table only (F11)", "table-only", "header-button")
            oTableOnly:Anchor   = oThemeButton:Anchor
            oTableOnly:Margin   = NEW Padding(0).
        oThemeButton:Click:Subscribe(OnTheme).
        oTableOnly:Click:Subscribe(OnTableOnly).

        oHeader:Controls:Add(oLogo, 0, 0).
        oHeader:Controls:Add(oTexts, 1, 0).
        oHeader:Controls:Add(oThemeButton, 2, 0).
        oHeader:Controls:Add(oTableOnly, 3, 0).
        RETURN oHeader.

    END METHOD.

    METHOD PRIVATE Control CreateTabs():

        DEFINE VARIABLE oButton AS Button    NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        DEFINE VARIABLE cNames  AS CHARACTER NO-UNDO INITIAL "servers,databases,monitor".
        DEFINE VARIABLE cTexts  AS CHARACTER NO-UNDO INITIAL "&Servers,Data&bases,&Monitor".

        ASSIGN
            oTabs         = oTheme:CreateStack(TRUE, "surface")
            oTabs:Dock    = DockStyle:Top
            oTabs:Padding = NEW Padding(8, 3, 8, 3).
        DO i = 1 TO 3:
            oButton = oTheme:CreateButton(ENTRY(i, cTexts), ENTRY(i, cNames), "tab").
            oButton:Click:Subscribe(OnTab).
            oTabs:Controls:Add(oButton).
        END.
        RETURN oTabs.

    END METHOD.

    METHOD PRIVATE VOID UpdateWindow():

        DEFINE VARIABLE cScreen AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.

        cScreen = oApp:Connector:Screen.
        CASE cScreen:
            WHEN "servers"   THEN oServers:UpdateScreen().
            WHEN "databases" THEN oDatabases:UpdateScreen().
        END CASE.
        ASSIGN
            oServers:Visible   = cScreen EQ "servers"
            oDatabases:Visible = cScreen EQ "databases"
            oMonitor:Visible   = cScreen EQ "monitor".

        DO i = 0 TO oTabs:Controls:Count - 1:
            ASSIGN
                oTabs:Controls[i]:Tag  = BOX(IF oTabs:Controls[i]:Name EQ cScreen THEN "current-tab" ELSE "tab")
                /* Not only the colour shows the current one */
                oTabs:Controls[i]:Font = (IF oTabs:Controls[i]:Name EQ cScreen THEN oTheme:StrongFont ELSE oTheme:TextFont).
        END.
        oTheme:PaintAll(oTabs).

        ShowParts().
        UpdateStatus().

        /* Last, because opening the monitor can load its data at once */
        IF cScreen NE cShown THEN DO:
            IF cShown EQ "monitor" THEN oMonitor:CloseScreen().
            cShown = cScreen.
            IF cScreen EQ "monitor" THEN oMonitor:OpenScreen().
        END.

    END METHOD.

    METHOD PRIVATE VOID UpdateStatus():

        DEFINE VARIABLE iCritical AS INTEGER NO-UNDO.

        /* In the title, so that the taskbar shows it while another app covers the window */
        IF oApp:Connector:Screen EQ "monitor" THEN iCritical = oApp:Monitor:View:CriticalCount.
        THIS-OBJECT:Text = (IF iCritical EQ 0 THEN "" ELSE SUBSTITUTE("(&1) ", iCritical)) + cTitle.

        ASSIGN
            oStatus:Text      = DescribeStatus().
        /* The sun or the moon */
        IF oApp:Preferences:DarkMode THEN
            oTheme:SetIcon(oThemeButton, 59142, "Light mode").
        ELSE
            oTheme:SetIcon(oThemeButton, 59144, "Dark mode").
        oSaveWarning:ShowMessage(IF oApp:Settings:ShowSaveWarning
            THEN "Your settings cannot be saved. Changes work for now, but will be forgotten when you close the app." ELSE "",
            "warning", "", "Dismiss").
        Theme:KeepOrder(THIS-OBJECT, oOrder).

    END METHOD.

    METHOD PRIVATE CHARACTER DescribeStatus():

        DEFINE VARIABLE oDatabase AS JsonObject NO-UNDO.
        DEFINE VARIABLE cState    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cLabel    AS CHARACTER  NO-UNDO.

        IF oApp:Servers:ActiveId EQ ? THEN
            RETURN "No active server selected".
        cState = (
            IF oApp:Connector:ConnectingTo NE "" THEN "connecting"
            ELSE IF oApp:Connector:RestoreFailed
                OR (oApp:Servers:ActiveId EQ Servers:LocalId AND oApp:Selection:Databases:Length EQ 0) THEN "disconnected"
            ELSE IF oApp:Monitor:Stale THEN "stale"
            ELSE "connected").
        oDatabase = oApp:Selection:GetDatabase().
        IF VALID-OBJECT(oDatabase) THEN DO:
            cLabel = JsonReader:GetText(oDatabase, "label").
            IF cLabel EQ ? OR cLabel EQ "" THEN cLabel = oApp:Selection:DatabaseId.
            /* The database says more than the server, and there is no room for both */
            IF lNarrow EQ TRUE THEN RETURN cLabel + " (" + cState + ")".
            cLabel = " - " + cLabel.
        END.
        RETURN oApp:Servers:GetName(oApp:Servers:ActiveId) + " (" + cState + ")" + cLabel.

    END METHOD.

    /* The images are next to the classes, in the source and in the built app. The window works without them */
    METHOD PRIVATE CHARACTER FindImage ( INPUT pcFile AS CHARACTER ):
        DEFINE VARIABLE cPath AS CHARACTER NO-UNDO.
        cPath = SEARCH("tablescope/ui/" + pcFile).
        IF cPath EQ ? THEN RETURN ?.
        RETURN System.IO.Path:GetFullPath(cPath).
    END METHOD.

    METHOD PRIVATE VOID SetIcon():
        DEFINE VARIABLE cPath AS CHARACTER NO-UNDO.
        cPath = FindImage("icon.ico").
        IF cPath NE ? THEN THIS-OBJECT:Icon = NEW System.Drawing.Icon(cPath).
    END METHOD.

    METHOD PRIVATE VOID OnDisposed ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oApp:Connector:Changed:Unsubscribe(OnChanged).
        oApp:Monitor:Changed:Unsubscribe(OnMonitorChanged).
        oApp:Close().
        IF VALID-OBJECT(THIS-OBJECT:HostSession) THEN THIS-OBJECT:HostSession:Restore().
    END METHOD.

    METHOD PRIVATE VOID OnChanged():
        UpdateWindow().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnMonitorChanged():
        UpdateStatus().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    /* F5 refreshes, wherever the focus is. F11 shows only the table and everything again, which Escape does too */
    METHOD OVERRIDE PROTECTED VOID OnKeyDown ( INPUT poArgs AS KeyEventArgs ):
        SUPER:OnKeyDown(poArgs).
        IF oApp:Connector:Screen NE "monitor" THEN RETURN.
        CASE poArgs:KeyCode:
            WHEN Keys:F5 THEN DO:
                poArgs:Handled = TRUE.
                oApp:Monitor:RefreshNow().
            END.
            WHEN Keys:F11 THEN DO:
                poArgs:Handled = TRUE.
                oMonitor:SetTableOnly(NOT oApp:Preferences:TableOnly).
            END.
            WHEN Keys:Escape THEN
                IF oApp:Preferences:TableOnly THEN DO:
                    poArgs:Handled = TRUE.
                    oMonitor:SetTableOnly(FALSE).
                END.
        END CASE.
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnTab ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        CASE CAST(poSender, Button):Name:
            WHEN "servers"   THEN oApp:Connector:ShowServers().
            WHEN "databases" THEN oApp:Connector:ShowDatabases().
            WHEN "monitor"   THEN oApp:Connector:ShowMonitor().
        END CASE.
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnTheme ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oApp:Preferences:SetDarkMode(NOT oApp:Preferences:DarkMode).
        UpdateWindow().
        oTheme:PaintAll(THIS-OBJECT).
        oMonitor:PaintGrid().
        oTheme:PaintTitle(THIS-OBJECT).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnTableOnly ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oMonitor:SetTableOnly(TRUE).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnDismissSaveWarning():
        oApp:Settings:DismissSaveWarning().
        UpdateWindow().
    END METHOD.

END CLASS.
