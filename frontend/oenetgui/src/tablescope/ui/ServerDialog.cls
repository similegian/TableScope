/* Adds a server or changes one */

USING System.Windows.Forms.*.
USING tablescope.Servers.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.ServerDialog INHERITS Progress.Windows.Form:

    DEFINE PRIVATE VARIABLE oTheme       AS Theme           NO-UNDO.
    DEFINE PRIVATE VARIABLE oServers     AS Servers         NO-UNDO.
    DEFINE PRIVATE VARIABLE cServerId    AS CHARACTER       NO-UNDO.
    DEFINE PRIVATE VARIABLE oFields      AS FlowLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oName        AS TextBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oUrl         AS TextBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oDescription AS TextBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oProblem     AS Label           NO-UNDO.

    /* pcServerId is ? for a new server */
    CONSTRUCTOR PUBLIC ServerDialog ( INPUT poTheme AS Theme, INPUT poServers AS Servers, INPUT pcServerId AS CHARACTER ):

        DEFINE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oSave    AS Button          NO-UNDO.
        DEFINE VARIABLE oCancel  AS Button          NO-UNDO.

        SUPER().
        ASSIGN
            oTheme                      = poTheme
            oServers                    = poServers
            cServerId                   = pcServerId
            THIS-OBJECT:Text            = (IF pcServerId EQ ? THEN "Add server" ELSE "Edit server")
            THIS-OBJECT:Font            = oTheme:TextFont
            THIS-OBJECT:FormBorderStyle = FormBorderStyle:FixedDialog
            THIS-OBJECT:StartPosition   = FormStartPosition:CenterParent
            THIS-OBJECT:MaximizeBox     = FALSE
            THIS-OBJECT:MinimizeBox     = FALSE
            THIS-OBJECT:ShowInTaskbar   = FALSE
            THIS-OBJECT:AutoSize        = TRUE
            THIS-OBJECT:AutoSizeMode    = AutoSizeMode:GrowAndShrink
            THIS-OBJECT:Tag             = BOX("surface")
            oFields                     = oTheme:CreateStack(FALSE, "surface")
            oFields:Padding             = NEW Padding(16, 12, 16, 12).

        ASSIGN
            oName        = AddField("&Name", "name", 1)
            oUrl         = AddField("&Base URL, for example http://localhost:3001", "url", 1)
            oDescription = AddField("&Description", "description", 3).
        IF pcServerId NE ? THEN
            ASSIGN
                oName:Text        = oServers:GetName(pcServerId)
                oUrl:Text         = oServers:GetBaseUrl(pcServerId)
                oDescription:Text = oServers:GetDescription(pcServerId).

        ASSIGN
            oProblem             = oTheme:CreateLabel("", "danger-text")
            oProblem:Name        = "problem"
            oProblem:Visible     = FALSE
            oProblem:MaximumSize = NEW System.Drawing.Size(420, 0).
        oFields:Controls:Add(oProblem).

        ASSIGN
            oButtons             = oTheme:CreateStack(TRUE, "")
            oButtons:Margin      = NEW Padding(0, 10, 0, 0)
            oSave                = oTheme:CreateButton(IF pcServerId EQ ? THEN "Save server" ELSE "Save changes", "save", "primary")
            oCancel              = oTheme:CreateButton("Cancel", "cancel", "secondary")
            oCancel:DialogResult = DialogResult:Cancel.
        oButtons:Controls:Add(oSave).
        oButtons:Controls:Add(oCancel).
        oFields:Controls:Add(oButtons).
        THIS-OBJECT:Controls:Add(oFields).

        oSave:Click:Subscribe(OnSave).
        ASSIGN
            THIS-OBJECT:AcceptButton = oSave
            THIS-OBJECT:CancelButton = oCancel.
        oTheme:PaintAll(THIS-OBJECT).
        oTheme:PrepareWindow(THIS-OBJECT).

    END CONSTRUCTOR.

    METHOD PRIVATE TextBox AddField ( INPUT pcLabel AS CHARACTER, INPUT pcName AS CHARACTER, INPUT piLines AS INTEGER ):

        DEFINE VARIABLE oLabel AS Label   NO-UNDO.
        DEFINE VARIABLE oBox   AS TextBox NO-UNDO.

        oLabel = oTheme:CreateLabel(pcLabel, "text").
        /* The label comes right before its field, so its shortcut key and screen readers lead there */
        oLabel:UseMnemonic = TRUE.
        oFields:Controls:Add(oLabel).

        oBox = NEW TextBox().
        ASSIGN
            oBox:Name           = pcName
            oBox:AccessibleName = REPLACE(ENTRY(1, pcLabel), "&", "")
            oBox:Font           = oTheme:TextFont
            oBox:BorderStyle    = BorderStyle:FixedSingle
            oBox:Tag            = BOX("input")
            oBox:Margin         = NEW Padding(0, 0, 0, 10)
            oBox:Width          = 420.
        IF piLines GT 1 THEN
            ASSIGN
                oBox:Multiline     = TRUE
                oBox:AcceptsReturn = TRUE
                oBox:Height        = 20 * piLines.
        oFields:Controls:Add(oBox).
        RETURN oBox.

    END METHOD.

    /* A problem is shown in the dialog, which stays open so that nothing typed is lost */
    METHOD PRIVATE VOID OnSave ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):

        DEFINE VARIABLE cProblem AS CHARACTER NO-UNDO.

        cProblem = (IF cServerId EQ ?
                    THEN oServers:AddServer(oName:Text, oUrl:Text, oDescription:Text)
                    ELSE oServers:ChangeServer(cServerId, oName:Text, oUrl:Text, oDescription:Text)).
        IF cProblem EQ "" THEN DO:
            THIS-OBJECT:DialogResult = DialogResult:OK.
            THIS-OBJECT:Close().
            RETURN.
        END.
        ASSIGN
            oProblem:Text    = cProblem
            oProblem:Visible = TRUE.

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

END CLASS.
