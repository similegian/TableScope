/* The databases of the chosen server */

USING Progress.Json.ObjectModel.JsonObject.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.DatabasesScreen INHERITS Progress.Windows.UserControl:

    DEFINE PRIVATE VARIABLE oApp     AS App             NO-UNDO.
    DEFINE PRIVATE VARIABLE oTheme   AS Theme           NO-UNDO.
    DEFINE PRIVATE VARIABLE oMessage AS MessageBar      NO-UNDO.
    DEFINE PRIVATE VARIABLE oList    AS FlowLayoutPanel NO-UNDO.
    /* What the list was built from */
    DEFINE PRIVATE VARIABLE oOrder   AS Control          NO-UNDO EXTENT.
    DEFINE PRIVATE VARIABLE lcShown  AS LONGCHAR        NO-UNDO.

    CONSTRUCTOR PUBLIC DatabasesScreen ( INPUT poApp AS App, INPUT poTheme AS Theme ):
        SUPER().
        ASSIGN
            oApp             = poApp
            oTheme           = poTheme
            oMessage         = NEW MessageBar(oTheme)
            oList            = oTheme:CreateStack(FALSE, "background")
            oList:AutoSize   = FALSE
            oList:AutoScroll = TRUE
            oList:Dock       = DockStyle:Fill
            oList:Padding    = NEW Padding(16, 12, 16, 12)
            THIS-OBJECT:Tag  = BOX("background").
        THIS-OBJECT:Controls:Add(oList).
        THIS-OBJECT:Controls:Add(oMessage).
        Theme:OrderTabs(THIS-OBJECT).
        oOrder = Theme:GetOrder(THIS-OBJECT).
        oMessage:FirstChosen:Subscribe(OnRetry).
        oMessage:SecondChosen:Subscribe(OnBack).
    END CONSTRUCTOR.

    METHOD PUBLIC VOID UpdateScreen():

        DEFINE VARIABLE lcDatabases AS LONGCHAR NO-UNDO.
        DEFINE VARIABLE i           AS INTEGER  NO-UNDO.

        IF oApp:Connector:ConnectingTo NE "" THEN
            oMessage:ShowMessage(SUBSTITUTE("Loading the databases of &1...", oApp:Connector:ConnectingTo), "surface", "", "Back to the servers").
        ELSE IF oApp:Connector:UnavailableMessage NE "" THEN
            oMessage:ShowMessage(oApp:Connector:UnavailableMessage, "warning", "Try again", "Back to the servers").
        ELSE
            oMessage:ShowMessage(oApp:Connector:ErrorMessage, "danger", IF oApp:Connector:ListFailed THEN "Try again" ELSE "",
                "Back to the servers").

        Theme:KeepOrder(THIS-OBJECT, oOrder).

        oApp:Selection:Databases:Write(lcDatabases).
        IF lcDatabases EQ lcShown THEN RETURN.
        lcShown = lcDatabases.

        oList:SuspendLayout().
        DO WHILE oList:Controls:Count GT 0:
            oList:Controls[0]:Dispose().
        END.
        oList:Controls:Add(oTheme:CreateLabel("Select a database", "heading")).
        DO i = 1 TO oApp:Selection:Databases:Length:
            oList:Controls:Add(CreateChoice(oApp:Selection:Databases:GetJsonObject(i))).
        END.
        oTheme:PaintAll(oList).
        oList:ResumeLayout(TRUE).

    END METHOD.

    METHOD PRIVATE Button CreateChoice ( INPUT poDatabase AS JsonObject ):

        DEFINE VARIABLE oButton   AS Button    NO-UNDO.
        DEFINE VARIABLE cId       AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cLabel    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cHost     AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cPlatform AS CHARACTER NO-UNDO.

        ASSIGN
            cId       = poDatabase:GetCharacter("db_id")
            cLabel    = JsonReader:GetText(poDatabase, "label")
            cHost     = JsonReader:GetText(poDatabase, "host")
            cPlatform = JsonReader:GetText(poDatabase, "platform").
        IF cLabel EQ ? OR cLabel EQ "" THEN cLabel = cId.

        oButton = oTheme:CreateButton(cLabel + CHR(10) + cId
            + (IF cHost EQ ? OR cHost EQ "" THEN "" ELSE " - " + cHost)
            + (IF cPlatform EQ ? OR cPlatform EQ "" THEN "" ELSE " - " + cPlatform), cId, "secondary").
        ASSIGN
            oButton:UseMnemonic = FALSE
            oButton:TextAlign   = System.Drawing.ContentAlignment:MiddleLeft
            oButton:MinimumSize = NEW System.Drawing.Size(300, 52)
            oButton:Margin      = NEW Padding(0, 4, 0, 4).
        oButton:Click:Subscribe(OnChoice).
        RETURN oButton.

    END METHOD.

    METHOD PRIVATE VOID OnChoice ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oApp:Connector:ChooseDatabase(CAST(poSender, Button):Name).
        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID OnRetry():
        oApp:Connector:ShowDatabases().
    END METHOD.

    METHOD PRIVATE VOID OnBack():
        oApp:Connector:ShowServers().
    END METHOD.

END CLASS.
