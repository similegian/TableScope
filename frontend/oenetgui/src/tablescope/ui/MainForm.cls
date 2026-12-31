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
    DEFINE PRIVATE VARIABLE oMonitor     AS Panel           NO-UNDO.
    DEFINE PRIVATE VARIABLE oHeader      AS TableLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oLogo        AS PictureBox      NO-UNDO.
    DEFINE PRIVATE VARIABLE oBrand       AS Label           NO-UNDO.
    DEFINE PRIVATE VARIABLE oOrder       AS Control         NO-UNDO EXTENT.
    /* ? until the window has a size */
    DEFINE PRIVATE VARIABLE lNarrow      AS LOGICAL         NO-UNDO INITIAL ?.

    CONSTRUCTOR PUBLIC MainForm ( INPUT poApp AS App ):

        DEFINE VARIABLE oContents AS Panel NO-UNDO.

        SUPER().
        ASSIGN
            oApp                      = poApp
            oTheme                    = NEW Theme(oApp:Preferences)
            THIS-OBJECT:Text          = "TableScope"
            THIS-OBJECT:Font          = oTheme:TextFont
            THIS-OBJECT:MinimumSize   = NEW System.Drawing.Size(420, 360)
            THIS-OBJECT:StartPosition = FormStartPosition:Manual
            THIS-OBJECT:Tag           = BOX("background")
            oContents                 = NEW Panel()
            oContents:Dock            = DockStyle:Fill
            oSaveWarning              = NEW MessageBar(oTheme)
            oServers                  = NEW ServersScreen(oApp, oTheme)
            oDatabases                = NEW DatabasesScreen(oApp, oTheme)
            oMonitor                  = NEW Panel()
            oMonitor:Tag              = BOX("background")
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
        oPlace = Screen:PrimaryScreen:WorkingArea.
        THIS-OBJECT:Bounds = NEW System.Drawing.Rectangle(oPlace:Right - 460, oPlace:Top, 460, oPlace:Height).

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
        UpdateStatus().

    END METHOD.

    METHOD PRIVATE Panel CreateHeader():

        DEFINE VARIABLE oTexts  AS FlowLayoutPanel  NO-UNDO.

        ASSIGN
            oHeader             = NEW TableLayoutPanel()
            oHeader:Dock        = DockStyle:Top
            oHeader:Height      = 64
            oHeader:ColumnCount = 3
            oHeader:Tag         = BOX("header")
            oLogo               = NEW PictureBox()
            oLogo:Size          = NEW System.Drawing.Size(48, 48)
            oLogo:SizeMode      = PictureBoxSizeMode:Zoom
            oLogo:Margin        = NEW Padding(0, 0, 8, 0)
            oLogo:Image         = LoadImage("logo.png").
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oHeader:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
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
            oThemeButton:Anchor = CAST(Progress.Util.EnumHelper:Or(AnchorStyles:Top, AnchorStyles:Right), AnchorStyles).
        oThemeButton:Click:Subscribe(OnTheme).

        oHeader:Controls:Add(oLogo, 0, 0).
        oHeader:Controls:Add(oTexts, 1, 0).
        oHeader:Controls:Add(oThemeButton, 2, 0).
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

        UpdateStatus().

    END METHOD.

    METHOD PRIVATE VOID UpdateStatus():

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
    METHOD PRIVATE System.Drawing.Image LoadImage ( INPUT pcFile AS CHARACTER ):
        DEFINE VARIABLE cPath AS CHARACTER NO-UNDO.
        cPath = SEARCH("tablescope/ui/" + pcFile).
        IF cPath EQ ? THEN RETURN ?.
        RETURN System.Drawing.Image:FromFile(System.IO.Path:GetFullPath(cPath)).
    END METHOD.

    METHOD PRIVATE VOID SetIcon():
        DEFINE VARIABLE oImage AS System.Drawing.Image NO-UNDO.
        oImage = LoadImage("icon.png").
        IF VALID-OBJECT(oImage) THEN
            THIS-OBJECT:Icon = System.Drawing.Icon:FromHandle(CAST(oImage, System.Drawing.Bitmap):GetHicon()).
    END METHOD.

    METHOD PRIVATE VOID OnDisposed ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oApp:Connector:Changed:Unsubscribe(OnChanged).
    END METHOD.

    METHOD PRIVATE VOID OnChanged():
        UpdateWindow().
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
        oTheme:PaintTitle(THIS-OBJECT).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnDismissSaveWarning():
        oApp:Settings:DismissSaveWarning().
        UpdateWindow().
    END METHOD.

END CLASS.
