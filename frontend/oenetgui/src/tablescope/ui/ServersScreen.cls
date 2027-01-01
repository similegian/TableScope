/* The databases of this session and the saved servers */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.ServersScreen INHERITS Progress.Windows.UserControl:

    DEFINE PRIVATE VARIABLE oApp     AS App              NO-UNDO.
    DEFINE PRIVATE VARIABLE oTheme   AS Theme            NO-UNDO.
    DEFINE PRIVATE VARIABLE oMessage AS MessageBar       NO-UNDO.
    /* The list does not scroll itself, because it would also scroll sideways as soon as it scrolls down */
    DEFINE PRIVATE VARIABLE oScroll  AS Panel            NO-UNDO.
    DEFINE PRIVATE VARIABLE oList    AS TableLayoutPanel NO-UNDO.
    /* What the list was built from */
    DEFINE PRIVATE VARIABLE oOrder   AS Control          NO-UNDO EXTENT.
    DEFINE PRIVATE VARIABLE lcShown  AS LONGCHAR         NO-UNDO.
    DEFINE PRIVATE VARIABLE lNarrow  AS LOGICAL          NO-UNDO.

    CONSTRUCTOR PUBLIC ServersScreen ( INPUT poApp AS App, INPUT poTheme AS Theme ):
        SUPER().
        ASSIGN
            oApp                   = poApp
            oTheme                 = poTheme
            oMessage               = NEW MessageBar(oTheme)
            oList                  = NEW TableLayoutPanel()
            oList:Dock             = DockStyle:Top
            oList:AutoSize         = TRUE
            oList:AutoSizeMode     = AutoSizeMode:GrowAndShrink
            oList:ColumnCount      = 1
            oList:Padding          = NEW Padding(16, 12, 16, 12)
            oList:Tag              = BOX("background")
            oScroll                = NEW Panel()
            oScroll:Name           = "server-list"
            oScroll:Dock           = DockStyle:Fill
            oScroll:AutoScroll     = TRUE
            oScroll:Tag            = BOX("background")
            THIS-OBJECT:Tag        = BOX("background").
        oList:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oScroll:Controls:Add(oList).
        /* The last one added is docked first */
        THIS-OBJECT:Controls:Add(oScroll).
        THIS-OBJECT:Controls:Add(oMessage).
        Theme:OrderTabs(THIS-OBJECT).
        oOrder = Theme:GetOrder(THIS-OBJECT).
        oMessage:FirstChosen:Subscribe(OnFirst).
        oMessage:SecondChosen:Subscribe(OnSecond).
    END CONSTRUCTOR.

    /* In a narrow window the buttons are below the texts */
    METHOD PUBLIC VOID SetNarrow ( INPUT plNarrow AS LOGICAL ):
        ASSIGN
            lNarrow       = plNarrow
            oList:Padding = (IF lNarrow THEN NEW Padding(6, 8, 6, 8) ELSE NEW Padding(16, 12, 16, 12))
            lcShown       = "".
        BuildList().
    END METHOD.

    METHOD PUBLIC VOID UpdateScreen():

        IF oApp:Connector:ConnectingTo NE "" THEN
            oMessage:ShowMessage(SUBSTITUTE("Connecting to &1...", oApp:Connector:ConnectingTo), "surface", "", "Choose another server").
        ELSE IF oApp:Connector:VersionWarning NE "" THEN
            oMessage:ShowMessage(oApp:Connector:VersionWarning, "warning", "Go back", "Proceed anyway").
        ELSE
            oMessage:ShowMessage(oApp:Connector:ErrorMessage, "danger", "", "Dismiss").

        Theme:KeepOrder(THIS-OBJECT, oOrder).
        BuildList().

    END METHOD.

    METHOD PRIVATE VOID BuildList():

        DEFINE VARIABLE oServerList AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oServer     AS JsonObject NO-UNDO.
        DEFINE VARIABLE oFocused    AS Control    NO-UNDO.
        DEFINE VARIABLE oAdd        AS Button     NO-UNDO.
        DEFINE VARIABLE lcServers   AS LONGCHAR   NO-UNDO.
        DEFINE VARIABLE cFocused    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE i           AS INTEGER    NO-UNDO.

        oServerList = oApp:Servers:GetList().
        oServerList:Write(lcServers).
        lcServers = lcServers + oApp:Connections:GetNames().
        IF lcServers EQ lcShown THEN RETURN.
        lcShown = lcServers.

        oFocused = THIS-OBJECT:ActiveControl.
        IF VALID-OBJECT(oFocused) THEN cFocused = oFocused:Name.

        oList:SuspendLayout().
        DO WHILE oList:Controls:Count GT 0:
            oList:Controls[0]:Dispose().
        END.
        oList:RowCount = 0.

        AddRow(oTheme:CreateLabel("Servers", "heading")).
        AddRow(oTheme:CreateLabel("Select a server or connect a database.", "muted")).
        AddLocalCard().
        DO i = 1 TO oServerList:Length:
            oServer = oServerList:GetJsonObject(i).
            AddServerCard(oServer:GetCharacter("id"), oServer:GetCharacter("name"), oServer:GetCharacter("baseUrl"),
                oServer:GetCharacter("description")).
        END.
        IF oServerList:Length EQ 0 THEN
            AddRow(oTheme:CreateLabel("No servers configured yet.", "muted")).
        oAdd        = CreateChoice("&Add server...", "add", "secondary", "").
        oAdd:Margin = NEW Padding(0, 8, 0, 0).
        AddRow(oAdd).

        oTheme:PaintAll(oList).
        oList:ResumeLayout(TRUE).

        /* The button that was used may be a new one now */
        IF cFocused NE "" THEN
            FocusControl(cFocused).

    END METHOD.

    METHOD PRIVATE VOID AddLocalCard():

        DEFINE VARIABLE oTexts   AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oRow     AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE cNames   AS CHARACTER       NO-UNDO.
        DEFINE VARIABLE cName    AS CHARACTER       NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER         NO-UNDO.

        ASSIGN
            cNames   = oApp:Connections:GetNames()
            oTexts   = oTheme:CreateStack(FALSE, "surface")
            oButtons = oTheme:CreateStack(TRUE, "surface").
        oTexts:Controls:Add(oTheme:CreateLabel(Servers:LocalName, "strong")).
        IF cNames EQ "" THEN
            oTexts:Controls:Add(oTheme:CreateLabel("Not connected. This needs no server.", "muted")).
        DO i = 1 TO NUM-ENTRIES(cNames):
            ASSIGN
                cName = ENTRY(i, cNames)
                oRow  = oTheme:CreateStack(TRUE, "surface").
            oRow:Controls:Add(CreateChoice("Disconnect", "disconnect|" + cName, "secondary", "Disconnect " + cName)).
            oRow:Controls:Add(oTheme:CreateLabel(cName, "text")).
            oRow:Controls[1]:Margin = NEW Padding(4, 7, 0, 0).
            oRow:Margin = NEW Padding(0, 2, 0, 2).
            oTexts:Controls:Add(oRow).
        END.

        IF cNames NE "" THEN
            oButtons:Controls:Add(CreateChoice("Connect", "connect|" + Servers:LocalId, "primary", "Connect to " + Servers:LocalName)).
        IF oApp:Connections:CanConnect THEN
            oButtons:Controls:Add(CreateChoice("Connect &database...", "database", (IF cNames EQ "" THEN "primary" ELSE "secondary"), "")).
        AddCard(oTexts, oButtons).

    END METHOD.

    METHOD PRIVATE VOID AddServerCard
        ( INPUT pcId          AS CHARACTER,
          INPUT pcName        AS CHARACTER,
          INPUT pcUrl         AS CHARACTER,
          INPUT pcDescription AS CHARACTER ):

        DEFINE VARIABLE oTexts   AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.

        ASSIGN
            oTexts   = oTheme:CreateStack(FALSE, "surface")
            oButtons = oTheme:CreateStack(TRUE, "surface").
        oTexts:Controls:Add(oTheme:CreateLabel(pcName, "strong")).
        oTexts:Controls:Add(oTheme:CreateLabel(pcUrl, "muted")).
        IF pcDescription NE "" THEN
            oTexts:Controls:Add(oTheme:CreateLabel(pcDescription, "muted")).
        oButtons:Controls:Add(CreateChoice("Connect", "connect|" + pcId, "primary", "Connect to " + pcName)).
        oButtons:Controls:Add(CreateChoice("Edit", "edit|" + pcId, "secondary", "Edit " + pcName)).
        oButtons:Controls:Add(CreateChoice("Remove", "remove|" + pcId, "secondary", "Remove " + pcName)).
        AddCard(oTexts, oButtons).

    END METHOD.

    METHOD PRIVATE VOID AddCard ( INPUT poTexts AS Control, INPUT poButtons AS Control ):

        DEFINE VARIABLE oCard AS TableLayoutPanel NO-UNDO.

        oCard = NEW TableLayoutPanel().
        ASSIGN
            oCard:AutoSize        = TRUE
            oCard:AutoSizeMode    = AutoSizeMode:GrowAndShrink
            oCard:Dock            = DockStyle:Top
            oCard:ColumnCount     = 2
            oCard:Padding         = NEW Padding(12, 10, 6, 10)
            oCard:Margin          = NEW Padding(0, 4, 0, 6)
            oCard:CellBorderStyle = TableLayoutPanelCellBorderStyle:None
            oCard:BorderStyle     = BorderStyle:FixedSingle
            oCard:Tag             = BOX("surface")
            poButtons:Anchor      = AnchorStyles:Right.
        oCard:ColumnStyles:Add(NEW ColumnStyle(SizeType:Percent, System.Convert:ToSingle(100))).
        oCard:ColumnStyles:Add(NEW ColumnStyle(SizeType:AutoSize)).
        oCard:Controls:Add(poTexts, 0, 0).
        IF lNarrow THEN DO:
            ASSIGN
                poButtons:Anchor = AnchorStyles:Left
                poButtons:Margin = NEW Padding(0, 6, 0, 0).
            oCard:Controls:Add(poButtons, 0, 1).
        END.
        ELSE
            oCard:Controls:Add(poButtons, 1, 0).
        AddRow(oCard).

    END METHOD.

    METHOD PRIVATE VOID AddRow ( INPUT poControl AS Control ):
        oList:RowCount = oList:RowCount + 1.
        oList:RowStyles:Add(NEW RowStyle(SizeType:AutoSize)).
        oList:Controls:Add(poControl, 0, oList:RowCount - 1).
    END METHOD.

    /* The name tells what the button does, and to which server or database */
    METHOD PRIVATE Button CreateChoice
        ( INPUT pcText        AS CHARACTER,
          INPUT pcName        AS CHARACTER,
          INPUT pcStyle       AS CHARACTER,
          INPUT pcDescription AS CHARACTER ):
        DEFINE VARIABLE oButton AS Button NO-UNDO.
        oButton = oTheme:CreateButton(pcText, pcName, pcStyle).
        /* Tells screen readers which of several equal buttons this is */
        IF pcDescription NE "" THEN oButton:AccessibleName = pcDescription.
        oButton:Click:Subscribe(OnChoice).
        RETURN oButton.
    END METHOD.

    METHOD PRIVATE VOID FocusControl ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oFound AS "System.Windows.Forms.Control[]" NO-UNDO.
        oFound = oList:Controls:Find(pcName, TRUE).
        IF oFound:Length GT 0 THEN
            CAST(oFound:GetValue(0), Control):Select().
    END METHOD.

    METHOD PRIVATE VOID OnChoice ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):

        DEFINE VARIABLE cChoice AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cId     AS CHARACTER NO-UNDO.

        ASSIGN
            cChoice = CAST(poSender, Button):Name
            cId     = SUBSTRING(cChoice, INDEX(cChoice + "|", "|") + 1)
            cChoice = ENTRY(1, cChoice, "|").
        CASE cChoice:
            WHEN "connect"    THEN oApp:Connector:ConnectServer(cId).
            WHEN "add"        THEN EditServer(?).
            WHEN "edit"       THEN EditServer(cId).
            WHEN "remove"     THEN RemoveServer(cId).
            WHEN "database"   THEN ConnectDatabase().
            WHEN "disconnect" THEN DO:
                oApp:Connections:DisconnectDatabase(cId).
                oApp:Connector:ForgetLocalDatabase(cId).
                UpdateScreen().
            END.
        END CASE.

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    METHOD PRIVATE VOID EditServer ( INPUT pcId AS CHARACTER ):

        DEFINE VARIABLE oDialog AS ServerDialog NO-UNDO.
        DEFINE VARIABLE oWindow AS Form         NO-UNDO.
        DEFINE VARIABLE cUrl    AS CHARACTER    NO-UNDO.

        cUrl    = oApp:Servers:GetBaseUrl(oApp:Servers:ActiveId).
        oDialog = NEW ServerDialog(oTheme, oApp:Servers, pcId).
        /* A variable, because ABL refuses a method call inside this statement */
        oWindow = THIS-OBJECT:FindForm().
        WAIT-FOR oDialog:ShowDialog(oWindow).
        /* Another server may use the same session numbers */
        IF oApp:Servers:GetBaseUrl(oApp:Servers:ActiveId) NE cUrl THEN
            oApp:Selection:SetSessions(?).
        UpdateScreen().

        FINALLY:
            IF VALID-OBJECT(oDialog) THEN oDialog:Dispose().
        END FINALLY.

    END METHOD.

    METHOD PRIVATE VOID RemoveServer ( INPUT pcId AS CHARACTER ):
        /* Enter presses No, so removing takes a deliberate choice */
        IF MessageBox:Show(THIS-OBJECT:FindForm(),
            SUBSTITUTE("Remove &1 (&2)?", oApp:Servers:GetName(pcId), oApp:Servers:GetBaseUrl(pcId)), "Remove server",
            MessageBoxButtons:YesNo, MessageBoxIcon:Warning, MessageBoxDefaultButton:Button2) EQ DialogResult:Yes THEN
            oApp:Servers:RemoveServer(pcId).
        UpdateScreen().
    END METHOD.

    METHOD PRIVATE VOID ConnectDatabase():
        IF oApp:Connections:ConnectDatabase() THEN
            oApp:Connector:ConnectServer(Servers:LocalId).
        UpdateScreen().
    END METHOD.

    METHOD PRIVATE VOID OnFirst():
        oApp:Connector:DismissVersionWarning().
    END METHOD.

    /* Its text says what it does */
    METHOD PRIVATE VOID OnSecond():
        IF oApp:Connector:VersionWarning NE "" THEN
            oApp:Connector:ConnectAnyway().
        ELSE
            oApp:Connector:ShowServers().
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

END CLASS.
