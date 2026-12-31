/* The threshold rules of the chosen database. Every change shows in the table at once */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING System.Windows.Forms.*.
USING tablescope.*.
USING tablescope.Formatter.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.ThresholdDialog INHERITS Progress.Windows.Form:

    DEFINE PRIVATE VARIABLE oApp       AS App             NO-UNDO.
    DEFINE PRIVATE VARIABLE oTheme     AS Theme           NO-UNDO.
    DEFINE PRIVATE VARIABLE oMetric    AS ComboBox        NO-UNDO.
    DEFINE PRIVATE VARIABLE oSeverity  AS ComboBox        NO-UNDO.
    DEFINE PRIVATE VARIABLE oLimit     AS TextBox         NO-UNDO.
    DEFINE PRIVATE VARIABLE oSave      AS Button          NO-UNDO.
    DEFINE PRIVATE VARIABLE oProblem   AS Label           NO-UNDO.
    DEFINE PRIVATE VARIABLE oList      AS FlowLayoutPanel NO-UNDO.
    /* The rule that is being changed, as metric|severity, or blank for a new one */
    DEFINE PRIVATE VARIABLE cEditing   AS CHARACTER       NO-UNDO.

    CONSTRUCTOR PUBLIC ThresholdDialog ( INPUT poApp AS App, INPUT poTheme AS Theme ):

        DEFINE VARIABLE oContents AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oFields   AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oClose    AS Button          NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER         NO-UNDO.

        SUPER().
        ASSIGN
            oApp                        = poApp
            oTheme                      = poTheme
            THIS-OBJECT:Text            = "Threshold rules"
            THIS-OBJECT:Font            = oTheme:TextFont
            THIS-OBJECT:FormBorderStyle = FormBorderStyle:FixedDialog
            THIS-OBJECT:StartPosition   = FormStartPosition:CenterParent
            THIS-OBJECT:MaximizeBox     = FALSE
            THIS-OBJECT:MinimizeBox     = FALSE
            THIS-OBJECT:ShowInTaskbar   = FALSE
            THIS-OBJECT:AutoSize        = TRUE
            THIS-OBJECT:AutoSizeMode    = AutoSizeMode:GrowAndShrink
            THIS-OBJECT:Tag             = BOX("surface")
            oContents                   = oTheme:CreateStack(FALSE, "surface")
            oContents:Padding           = NEW Padding(12, 10, 12, 10)
            oFields                     = oTheme:CreateStack(TRUE, "surface")
            oMetric                     = oTheme:CreateList("metric", "Column", 90)
            oSeverity                   = oTheme:CreateList("severity", "Severity", 90)
            oLimit                      = NEW TextBox()
            oLimit:Name                 = "limit"
            oLimit:AccessibleName       = "Limit"
            oLimit:Width                = 80
            oLimit:BorderStyle          = BorderStyle:FixedSingle
            oLimit:Tag                  = BOX("input")
            oLimit:Margin               = NEW Padding(0, 3, 8, 2)
            oSave                       = oTheme:CreateButton("Add rule", "save", "primary")
            oProblem                    = oTheme:CreateLabel("", "danger-text")
            oList                       = oTheme:CreateStack(FALSE, "surface")
            oList:Margin                = NEW Padding(0, 8, 0, 8)
            oClose                      = oTheme:CreateButton("Close", "close", "secondary")
            oClose:DialogResult         = DialogResult:Cancel.

        DO i = 1 TO NUM-ENTRIES(TableMarks:Metrics):
            oMetric:Items:Add(Capitalize(ENTRY(i, TableMarks:Metrics))).
        END.
        DO i = 1 TO NUM-ENTRIES(TableMarks:Severities):
            oSeverity:Items:Add(Capitalize(ENTRY(i, TableMarks:Severities))).
        END.

        oContents:Controls:Add(oTheme:CreateLabel("Marks a value in this database from the limit on.", "muted")).
        AddField(oFields, "&Column", oMetric).
        AddField(oFields, "&Severity", oSeverity).
        AddField(oFields, "&Limit", oLimit).
        oContents:Controls:Add(oFields).
        oContents:Controls:Add(oProblem).
        oContents:Controls:Add(oSave).
        oContents:Controls:Add(oList).
        oContents:Controls:Add(oClose).
        THIS-OBJECT:Controls:Add(oContents).
        ASSIGN
            oProblem:Name            = "problem"
            oProblem:Visible         = FALSE
            THIS-OBJECT:AcceptButton = oSave
            THIS-OBJECT:CancelButton = oClose.

        oSave:Click:Subscribe(OnSave).
        StartNewRule().
        UpdateList().
        oTheme:PaintAll(THIS-OBJECT).
        oTheme:PrepareWindow(THIS-OBJECT).

    END CONSTRUCTOR.

    /* The label is above its field */
    METHOD PRIVATE VOID AddField ( INPUT poFields AS FlowLayoutPanel, INPUT pcLabel AS CHARACTER, INPUT poField AS Control ):
        DEFINE VARIABLE oStack AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oLabel AS Label           NO-UNDO.
        ASSIGN
            oStack             = oTheme:CreateStack(FALSE, "surface")
            oLabel             = oTheme:CreateLabel(pcLabel, "text")
            oLabel:UseMnemonic = TRUE.
        oStack:Controls:Add(oLabel).
        oStack:Controls:Add(poField).
        poFields:Controls:Add(oStack).
    END METHOD.

    METHOD PRIVATE VOID StartNewRule():
        ASSIGN
            cEditing                = ""
            oMetric:SelectedIndex   = NUM-ENTRIES(TableMarks:Metrics) - 1
            oSeverity:SelectedIndex = 0
            oLimit:Text             = ""
            oSave:Text              = "Add rule".
    END METHOD.

    METHOD PRIVATE VOID UpdateList():

        DEFINE VARIABLE oRules AS JsonArray       NO-UNDO.
        DEFINE VARIABLE oRule  AS JsonObject      NO-UNDO.
        DEFINE VARIABLE oRow   AS FlowLayoutPanel NO-UNDO.
        DEFINE VARIABLE oLabel AS Label           NO-UNDO.
        DEFINE VARIABLE cKey   AS CHARACTER       NO-UNDO.
        DEFINE VARIABLE cText  AS CHARACTER       NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER         NO-UNDO.

        oList:SuspendLayout().
        DO WHILE oList:Controls:Count GT 0:
            oList:Controls[0]:Dispose().
        END.
        oRules = oApp:Marks:GetRules().
        IF oRules:Length EQ 0 THEN
            oList:Controls:Add(oTheme:CreateLabel("No rules for this database yet.", "muted")).
        DO i = 1 TO oRules:Length:
            ASSIGN
                oRule = oRules:GetJsonObject(i)
                cKey  = oRule:GetCharacter("metric") + "|" + oRule:GetCharacter("severity").
            cText = Formatter:FormatCell(oRule:GetInt64("limit")).
            ASSIGN
                cText         = SUBSTITUTE("&1 from &2: &3", Capitalize(oRule:GetCharacter("metric")), cText, oRule:GetCharacter("severity"))
                oRow          = oTheme:CreateStack(TRUE, "surface")
                oRow:Margin   = NEW Padding(0, 0, 0, 3)
                oLabel        = oTheme:CreateLabel(cText, "text")
                oLabel:Margin = NEW Padding(4, 6, 0, 0).
            oRow:Controls:Add(CreateChoice(59151, "Change " + cText, "edit|" + cKey)).
            oRow:Controls:Add(CreateChoice(59213, "Delete " + cText, "delete|" + cKey)).
            oRow:Controls:Add(oLabel).
            oList:Controls:Add(oRow).
        END.
        oTheme:PaintAll(oList).
        oList:ResumeLayout(TRUE).

    END METHOD.

    METHOD PRIVATE Button CreateChoice ( INPUT piSymbol AS INTEGER, INPUT pcText AS CHARACTER, INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oButton AS Button NO-UNDO.
        oButton = oTheme:CreateIconButton(piSymbol, pcText, pcName, "secondary").
        oButton:Click:Subscribe(OnChoice).
        RETURN oButton.
    END METHOD.

    METHOD PRIVATE VOID OnSave ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):

        DEFINE VARIABLE iLimit    AS INT64     NO-UNDO.
        DEFINE VARIABLE cMetric   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cSeverity AS CHARACTER NO-UNDO.

        iLimit = TableMarks:ParseLimit(oLimit:Text).
        ASSIGN
            oProblem:Text    = "Enter a positive whole number as the limit."
            oProblem:Visible = iLimit EQ ?.
        IF iLimit EQ ? THEN DO:
            oLimit:Select().
            RETURN.
        END.

        ASSIGN
            cMetric   = ENTRY(oMetric:SelectedIndex + 1, TableMarks:Metrics)
            cSeverity = ENTRY(oSeverity:SelectedIndex + 1, TableMarks:Severities).
        /* A rule that was moved to another column or severity takes the place of the old one */
        IF cEditing NE "" AND cEditing NE cMetric + "|" + cSeverity THEN
            oApp:Marks:RemoveRule(ENTRY(1, cEditing, "|"), ENTRY(2, cEditing, "|")).
        oApp:Marks:SaveRule(cMetric, cSeverity, iLimit).
        ShowChange().

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    METHOD PRIVATE VOID OnChoice ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):

        DEFINE VARIABLE oRules    AS JsonArray NO-UNDO.
        DEFINE VARIABLE cName     AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cMetric   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cSeverity AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER   NO-UNDO.

        ASSIGN
            cName     = CAST(poSender, Button):Name
            cMetric   = ENTRY(2, cName, "|")
            cSeverity = ENTRY(3, cName, "|").
        IF cName BEGINS "delete" THEN DO:
            oApp:Marks:RemoveRule(cMetric, cSeverity).
            ShowChange().
            RETURN.
        END.

        oRules = oApp:Marks:GetRules().
        DO i = 1 TO oRules:Length:
            IF oRules:GetJsonObject(i):GetCharacter("metric") EQ cMetric AND oRules:GetJsonObject(i):GetCharacter("severity") EQ cSeverity THEN
                oLimit:Text = STRING(oRules:GetJsonObject(i):GetInt64("limit")).
        END.
        ASSIGN
            cEditing                = cMetric + "|" + cSeverity
            oMetric:SelectedIndex   = LOOKUP(cMetric, TableMarks:Metrics) - 1
            oSeverity:SelectedIndex = LOOKUP(cSeverity, TableMarks:Severities) - 1
            oSave:Text              = "Save rule"
            oProblem:Visible        = FALSE.
        oLimit:Select().

        CATCH oError AS Progress.Lang.Error:
            ErrorBox:ShowError(oError).
        END CATCH.

    END METHOD.

    METHOD PRIVATE VOID ShowChange():
        oApp:Monitor:UpdateView().
        StartNewRule().
        UpdateList().
        oLimit:Select().
    END METHOD.

    METHOD PRIVATE CHARACTER Capitalize ( INPUT pcText AS CHARACTER ):
        RETURN CAPS(SUBSTRING(pcText, 1, 1)) + SUBSTRING(pcText, 2).
    END METHOD.

END CLASS.
