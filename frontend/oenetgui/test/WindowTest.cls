/* Presses the buttons of the real windows, with a fake server */

USING OpenEdge.Core.Assert.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS WindowTest:

    DEFINE PRIVATE VARIABLE cFile   AS CHARACTER  NO-UNDO.
    DEFINE PRIVATE VARIABLE oServer AS FakeServer NO-UNDO.
    DEFINE PRIVATE VARIABLE oApp    AS App        NO-UNDO.
    DEFINE PRIVATE VARIABLE oForm   AS MainForm   NO-UNDO.
    DEFINE PRIVATE VARIABLE cDialog AS CHARACTER  NO-UNDO.

    @Setup.
    METHOD PUBLIC VOID SetUp():
        ASSIGN
            cFile   = SESSION:TEMP-DIRECTORY + "tablescope-test-" + GUID + ".json"
            oServer = NEW FakeServer()
            oApp    = NEW App(cFile, oServer).
        oApp:Servers:AddServer("alpha & co", "http://alpha:3001", "The first one").
        oForm = NEW MainForm(oApp).
        oForm:Show().
        /* The narrow layout has tests of its own */
        oForm:Width = 900.
    END METHOD.

    @TearDown.
    METHOD PUBLIC VOID CleanUp():
        oForm:Dispose().
        OS-DELETE VALUE(cFile).
    END METHOD.

    /* The build runs this class with and without UTF-8 */
    @Test.
    METHOD PUBLIC VOID ShowsIconsInEveryCodePage():
        DEFINE VARIABLE oButton AS Control       NO-UNDO.
        DEFINE VARIABLE oText   AS System.Object NO-UNDO.
        DEFINE VARIABLE oChars  AS System.Object NO-UNDO.
        DEFINE VARIABLE iSymbol AS INTEGER       NO-UNDO.
        oButton = Windows:FindControl(oForm, "theme").
        /* Not as a CHARACTER, which cannot hold the symbol without UTF-8 */
        oText = oButton:GetType():GetProperty("Text"):GetValue(oButton).
        oChars = System.Type:GetType("System.String"):GetMethod("ToCharArray", System.Type:EmptyTypes):Invoke(oText, ?).
        iSymbol = System.Buffer:GetByte(CAST(oChars, System.Array), 0) + 256 * System.Buffer:GetByte(CAST(oChars, System.Array), 1).
        /* For the dark or the light theme */
        Assert:IsTrue(iSymbol EQ 59142 OR iSymbol EQ 59144).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID LeadsToTheMonitor():
        Assert:IsTrue(Windows:ShowsText(oForm, "alpha & co")).
        Assert:IsTrue(Windows:ShowsText(oForm, "The first one")).
        Press("connect|" + GetServerId()).
        Assert:IsTrue(Windows:ShowsText(oForm, "Connecting to alpha & co...")).
        oServer:Answer("health", "~{'version':'1'~}").
        oServer:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales','host':'db1'~},~{'db_id':'stock','label':'Stock'~}]~}").
        Assert:IsTrue(Windows:ShowsText(oForm, "Select a database")).
        Assert:IsTrue(Windows:ShowsText(oForm, "Sales" + CHR(10) + "sales - db1")).
        Press("sales").
        oServer:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals("monitor", oApp:Connector:Screen).
        Assert:IsTrue(Windows:ShowsText(oForm, "alpha & co (connected) - Sales")).
        /* And back with the tabs */
        Press("servers").
        Assert:IsTrue(Windows:ShowsText(oForm, "http://alpha:3001")).
        Press("monitor").
        Assert:Equals("monitor", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TriesAgainIfNoDatabaseCanBeRead():
        Press("connect|" + GetServerId()).
        oServer:Answer("health", "~{'version':'1'~}").
        oServer:Answer("databases", "~{'databases':[],'unavailable_db_ids':['sales']~}").
        Assert:IsTrue(Windows:ShowsText(oForm, 'None of the databases of "alpha & co" can be read now. Try again in a moment.')).
        /* Also if that fails */
        Press("first").
        oServer:RefuseWith("databases", "http", 500).
        Assert:IsTrue(Windows:ShowsText(oForm, "Failed to load databases from the server. The server answered with an error (500).")).
        Assert:IsTrue(Windows:ShowsText(oForm, "Try again")).
        Press("first").
        oServer:Answer("databases", "~{'databases':[~{'db_id':'sales'~}]~}").
        oServer:Answer("sessions", "~{'sessions':[]~}").
        Assert:Equals("monitor", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SaysWhatWentWrongUntilDismissed():
        Press("connect|" + GetServerId()).
        oServer:RefuseWith("health", "unreachable", 0).
        Assert:IsTrue(Windows:ShowsText(oForm, "Could not connect to the selected server. The server cannot be reached.")).
        Press("second").
        Assert:IsFalse(Windows:ShowsText(oForm, "Could not connect to the selected server. The server cannot be reached.")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StopsWaiting():
        Press("connect|" + GetServerId()).
        Press("second").
        oServer:Answer("health", "~{'version':'1'~}").
        Assert:Equals("servers", oApp:Connector:Screen).
        Assert:IsTrue(Windows:ShowsText(oForm, "No active server selected")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksBeforeUsingAnUnknownVersion():
        Press("connect|" + GetServerId()).
        oServer:Answer("health", "~{'version':'9'~}").
        Assert:IsTrue(Windows:ShowsText(oForm, "Server API version 9 may be incompatible with this client.")).
        Press("first").
        Assert:IsFalse(Windows:ShowsText(oForm, "Server API version 9 may be incompatible with this client.")).
        Press("connect|" + GetServerId()).
        oServer:Answer("health", "~{'version':'9'~}").
        Press("second").
        Assert:Equals("databases", oApp:Connector:Screen).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsAnAddedServer():
        oApp:Servers:AddServer("beta", "http://beta", "").
        Press("servers").
        Assert:IsTrue(Windows:ShowsText(oForm, "beta")).
        oApp:Servers:RemoveServer(GetServerId()).
        Press("servers").
        Assert:IsFalse(Windows:ShowsText(oForm, "alpha & co")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID KeepsTheServerDialogOpenUntilItIsRight():
        DEFINE VARIABLE oDialog AS ServerDialog NO-UNDO.
        oDialog = NEW ServerDialog(NEW Theme(oApp:Preferences), oApp:Servers, ?).
        oDialog:Show().
        Windows:PressIn(oDialog, "save").
        Assert:IsTrue(oDialog:Visible).
        Assert:IsTrue(Windows:ShowsText(oDialog, "Server name cannot be empty")).
        Windows:FindControl(oDialog, "name"):Text = "beta".
        Windows:FindControl(oDialog, "url"):Text = "http://beta".
        Windows:PressIn(oDialog, "save").
        Assert:IsFalse(oDialog:Visible).
        Assert:Equals(2, oApp:Servers:GetList():Length).
    END METHOD.

    /* The dialog waits for the user, so a timer uses it meanwhile */
    @Test.
    METHOD PUBLIC VOID AddsAServerWithTheRealDialog():
        DEFINE VARIABLE oTimer AS Timer NO-UNDO.
        Windows:AllowDialogs().
        oTimer = NEW Timer().
        oTimer:Interval = 300.
        oTimer:Tick:Subscribe(FillInDialog).
        oTimer:Start().
        Press("add").
        oTimer:Dispose().
        Assert:Equals("Add server", cDialog).
        Assert:IsTrue(Windows:ShowsText(oForm, "http://beta")).
    END METHOD.

    METHOD PRIVATE VOID FillInDialog ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        DEFINE VARIABLE oDialog AS Form NO-UNDO.
        CAST(poSender, Timer):Stop().
        oDialog = Application:OpenForms[Application:OpenForms:Count - 1].
        cDialog = oDialog:Text.
        Windows:FindControl(oDialog, "name"):Text = "beta".
        Windows:FindControl(oDialog, "url"):Text = "http://beta".
        Windows:PressIn(oDialog, "save").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID FillsInTheServerToEdit():
        DEFINE VARIABLE oDialog AS ServerDialog NO-UNDO.
        oDialog = NEW ServerDialog(NEW Theme(oApp:Preferences), oApp:Servers, GetServerId()).
        oDialog:Show().
        Assert:Equals("alpha & co", Windows:FindControl(oDialog, "name"):Text).
        Assert:Equals("The first one", Windows:FindControl(oDialog, "description"):Text).
        Windows:FindControl(oDialog, "url"):Text = "http://other".
        Windows:PressIn(oDialog, "save").
        Assert:Equals("http://other", oApp:Servers:GetBaseUrl(GetServerId())).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ShowsItsVersion():
        Assert:IsTrue(oForm:Text MATCHES "TableScope *.*.*").
    END METHOD.

    /* Windows needs small and large ones. An icon made from a picture would have only one */
    @Test.
    METHOD PUBLIC VOID HasAnIconWithAllSizes():
        DEFINE VARIABLE oStream AS System.IO.MemoryStream NO-UNDO.
        DEFINE VARIABLE oFile   AS System.IO.FileInfo     NO-UNDO.
        ASSIGN
            oStream = NEW System.IO.MemoryStream()
            oFile   = NEW System.IO.FileInfo(System.IO.Path:GetFullPath(SEARCH("tablescope/ui/icon.ico"))).
        oForm:Icon:Save(oStream).
        Assert:Equals(oFile:Length, oStream:Length).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID StartsAtTheSideAndRemembersItsPlace():
        DEFINE VARIABLE oOther AS MainForm NO-UNDO.
        DEFINE VARIABLE oArea  AS System.Drawing.Rectangle NO-UNDO.
        DEFINE VARIABLE iGap   AS INTEGER                  NO-UNDO.
        oArea = Screen:PrimaryScreen:WorkingArea.
        oOther = NEW MainForm(oApp).
        /* All but one pixel of the border is invisible, and has to be outside the screen */
        iGap = INTEGER((oOther:Width - oOther:ClientSize:Width) / 2) - 1.
        Assert:IsTrue(iGap GT 0).
        Assert:Equals(460, oOther:Width).
        Assert:Equals(oArea:Right + iGap, oOther:Right).
        Assert:Equals(oArea:Top, oOther:Top).
        Assert:Equals(oArea:Bottom + iGap, oOther:Bottom).
        oOther:Show().
        oOther:Bounds = NEW System.Drawing.Rectangle(10, 20, 500, 400).
        oOther:Close().
        oOther = NEW MainForm(oApp).
        Assert:Equals("10,20,500,400", SUBSTITUTE("&1,&2,&3,&4", oOther:Left, oOther:Top, oOther:Width, oOther:Height)).
        oOther:Dispose().
        /* That screen is gone */
        oApp:Preferences:SetWindowPlace("-9000,20,500,400").
        oOther = NEW MainForm(oApp).
        Assert:Equals(oArea:Right + iGap, oOther:Right).
        oOther:Dispose().
    END METHOD.

    /* The texts wrap, so there is never a reason to scroll sideways. Also not when the list has just become too long */
    @Test.
    METHOD PUBLIC VOID ScrollsTheServersOnlyDown():
        DEFINE VARIABLE oOther  AS MainForm          NO-UNDO.
        DEFINE VARIABLE oScroll AS ScrollableControl NO-UNDO.
        oApp:Servers:AddServer("long", "http://" + FILL("a-long-name.", 12) + "example:8820/tablescope/web", FILL("Many words ", 20)).
        oOther = NEW MainForm(oApp).
        oOther:Height = 760.
        oOther:Show().
        oScroll = CAST(Windows:FindControl(oOther, "server-list"), ScrollableControl).
        Assert:IsFalse(oScroll:VerticalScroll:Visible).
        oOther:Height = 400.
        Assert:IsTrue(oScroll:VerticalScroll:Visible).
        Assert:IsFalse(oScroll:HorizontalScroll:Visible).
        Assert:Equals("", Windows:FindCutOff(oOther)).
        oOther:Width = 900.
        Assert:IsFalse(oScroll:HorizontalScroll:Visible).
        Assert:Equals("", Windows:FindCutOff(oOther)).
        oOther:Dispose().
    END METHOD.

    @Test.
    METHOD PUBLIC VOID GoesFromTopToBottomWithTab():
        /* The header with the theme button, the tabs, the screen */
        Assert:IsTrue(GetTopLevel("theme"):TabIndex LT GetTopLevel("servers"):TabIndex).
        Assert:IsTrue(GetTopLevel("servers"):TabIndex LT GetTopLevel("add"):TabIndex).
    END METHOD.

    /* The part of the window that has this control */
    METHOD PRIVATE Control GetTopLevel ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oControl AS Control NO-UNDO.
        oControl = Windows:FindControl(oForm, pcName).
        DO WHILE NOT oControl:Parent:Equals(oForm):
            oControl = oControl:Parent.
        END.
        RETURN oControl.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID SwitchesToDarkAndBack():
        DEFINE VARIABLE cLight AS CHARACTER NO-UNDO.
        cLight = oForm:BackColor:Name.
        Press("theme").
        Assert:IsTrue(oForm:BackColor:Name NE cLight).
        Assert:IsTrue(oApp:Preferences:DarkMode).
        Press("theme").
        Assert:Equals(cLight, oForm:BackColor:Name).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID HasTheSameColorsInEveryTheme():
        DEFINE VARIABLE oTheme  AS Theme     NO-UNDO.
        DEFINE VARIABLE cLight  AS CHARACTER NO-UNDO EXTENT.
        DEFINE VARIABLE cDark   AS CHARACTER NO-UNDO EXTENT.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        cLight = ReadColorNames("light").
        cDark  = ReadColorNames("dark").
        Assert:Equals(EXTENT(cLight), EXTENT(cDark)).
        Assert:Equals(EXTENT(cLight), NUM-ENTRIES(Theme:ColorNames)).
        oTheme = NEW Theme(oApp:Preferences).
        DO i = 1 TO 2:
            oApp:Preferences:SetDarkMode(i EQ 1).
            /* Two different ones, because not everybody can tell the colours apart */
            Assert:IsTrue(oTheme:GetSign("warning") NE "" AND oTheme:GetSign("critical") NE "").
            Assert:IsTrue(oTheme:GetSign("warning") NE oTheme:GetSign("critical")).
        END.
        DO i = 1 TO EXTENT(cLight):
            /* These throw an error if it is missing or not a colour */
            oApp:Preferences:SetDarkMode(TRUE).
            oTheme:GetColor(cLight[i]).
            oApp:Preferences:SetDarkMode(FALSE).
            oTheme:GetColor(cDark[i]).
        END.
    END METHOD.

    /* Users change these files by hand */
    @Test.
    METHOD PUBLIC VOID SaysWhatIsWrongInATheme():
        Assert:IsTrue(ReadDamagedTheme("~{'name':'x',") MATCHES "The theme *json cannot be used. *").
        Assert:IsTrue(ReadDamagedTheme("~{'name':'x','dark':true,'signs':~{~}~}") MATCHES "*It needs a name, dark, signs and colors.").
        Assert:IsTrue(ReadDamagedTheme("~{'name':'x','dark':true,'signs':~{~},'colors':~{'text':'#12345z'~}~}") MATCHES "*cannot be used. text: *").
        Assert:IsTrue(ReadDamagedTheme("~{'name':'x','dark':true,'signs':~{~},'colors':~{'text':'#123456'~}~}") MATCHES "*The colour background is missing.").
        Assert:IsTrue(ReadThemeWithSigns("~{'critical':'!'~}") MATCHES "*needs two different signs*").
        Assert:IsTrue(ReadThemeWithSigns("~{'warning':'!','critical':'!'~}") MATCHES "*needs two different signs*").
        Assert:IsTrue(ReadThemeWithSigns("~{'warning':'','critical':'!'~}") MATCHES "*needs two different signs*").
        Assert:Equals("", ReadThemeWithSigns("~{'warning':'*','critical':'!'~}")).
    END METHOD.

    METHOD PRIVATE CHARACTER ReadThemeWithSigns ( INPUT pcSigns AS CHARACTER ):
        DEFINE VARIABLE cColors AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER   NO-UNDO.
        DO i = 1 TO NUM-ENTRIES(Theme:ColorNames):
            cColors = cColors + (IF i EQ 1 THEN "" ELSE ",") + SUBSTITUTE("'&1':'#123456'", ENTRY(i, Theme:ColorNames)).
        END.
        RETURN ReadDamagedTheme("~{'name':'x','dark':true,'signs':" + pcSigns + ",'colors':~{" + cColors + "~}~}").
    END METHOD.

    METHOD PRIVATE CHARACTER ReadDamagedTheme ( INPUT pcJson AS CHARACTER ):
        System.IO.File:WriteAllText(cFile, REPLACE(pcJson, "'", '"')).
        Theme:ReadTheme(cFile).
        RETURN "".
        CATCH oError AS Progress.Lang.Error:
            RETURN oError:GetMessage(1).
        END CATCH.
    END METHOD.

    METHOD PRIVATE CHARACTER EXTENT ReadColorNames ( INPUT pcTheme AS CHARACTER ):
        RETURN CAST(NEW Progress.Json.ObjectModel.ObjectModelParser():ParseFile(SEARCH("tablescope/themes/" + pcTheme + ".json")),
            Progress.Json.ObjectModel.JsonObject):GetJsonObject("colors"):GetNames().
    END METHOD.

    /* WCAG 2.1 AA asks for 4.5. The web app's browser tests check this with axe */
    @Test.
    METHOD PUBLIC VOID HasEnoughContrast():

        DEFINE VARIABLE oTheme AS Theme     NO-UNDO.
        DEFINE VARIABLE cPairs AS CHARACTER NO-UNDO INITIAL
            "text:background,text:surface,text:input,muted:background,muted:surface,accent:surface,primary-text:primary,secondary-text:secondary,warning-text:warning,danger-text:danger,danger-text:surface,text:bar,muted:bar,text:selected,reads:surface,creates:surface,updates:surface,deletes:surface,reads:selected,creates:selected,updates:selected,deletes:selected,total:selected,muted:selected,reads:row-pinned,creates:row-pinned,updates:row-pinned,deletes:row-pinned,total:row-pinned,muted:row-pinned,reads:row-warning,creates:row-warning,updates:row-warning,deletes:row-warning,total:row-warning,muted:row-warning,reads:row-critical,creates:row-critical,updates:row-critical,deletes:row-critical,total:row-critical,muted:row-critical,header-brand:header,header-text:header,large-updates:surface,cell-warning-text:cell-warning,cell-critical-text:cell-critical".
        DEFINE VARIABLE cPair  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cLow   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE deLow  AS DECIMAL   NO-UNDO.
        DEFINE VARIABLE deHigh AS DECIMAL   NO-UNDO.
        DEFINE VARIABLE deSwap AS DECIMAL   NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        DEFINE VARIABLE iTheme AS INTEGER   NO-UNDO.

        oTheme = NEW Theme(oApp:Preferences).
        DO iTheme = 1 TO 2:
            oApp:Preferences:SetDarkMode(iTheme EQ 2).
            DO i = 1 TO NUM-ENTRIES(cPairs):
                ASSIGN
                    cPair  = ENTRY(i, cPairs)
                    deLow  = GetLuminance(oTheme:GetColor(ENTRY(1, cPair, ":")))
                    deHigh = GetLuminance(oTheme:GetColor(ENTRY(2, cPair, ":"))).
                IF deLow GT deHigh THEN
                    ASSIGN
                        deSwap = deLow
                        deLow  = deHigh
                        deHigh = deSwap.
                /* 3 is enough for large text */
                IF (deHigh + 0.05) / (deLow + 0.05) LT (IF cPair BEGINS "large" THEN 3 ELSE 4.5) THEN
                    cLow = cLow + SUBSTITUTE(" &1 (&2)", cPair, (IF iTheme EQ 1 THEN "light" ELSE "dark")).
            END.
        END.
        Assert:Equals("", cLow).

    END METHOD.

    METHOD PRIVATE DECIMAL GetLuminance ( INPUT poColor AS System.Drawing.Color ):
        RETURN 0.2126 * GetLight(poColor:R) + 0.7152 * GetLight(poColor:G) + 0.0722 * GetLight(poColor:B).
    END METHOD.

    METHOD PRIVATE DECIMAL GetLight ( INPUT piPart AS INTEGER ):
        DEFINE VARIABLE dePart AS DECIMAL NO-UNDO.
        dePart = piPart / 255.
        RETURN (IF dePart LE 0.03928 THEN dePart / 12.92 ELSE EXP((dePart + 0.055) / 1.055, 2.4)).
    END METHOD.

    METHOD PRIVATE CHARACTER GetServerId():
        RETURN oApp:Servers:GetList():GetJsonObject(1):GetCharacter("id").
    END METHOD.

    METHOD PRIVATE VOID Press ( INPUT pcName AS CHARACTER ):
        Windows:PressIn(oForm, pcName).
    END METHOD.

END CLASS.
