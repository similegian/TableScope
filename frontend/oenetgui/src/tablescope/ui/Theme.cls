/* Colours and fonts, in light and dark. Controls say in their Tag what they are, and PaintAll gives them their colours */

USING Progress.Json.ObjectModel.JsonObject.
USING Progress.Json.ObjectModel.ObjectModelParser.
USING System.Drawing.*.
USING System.Windows.Forms.*.
USING tablescope.JsonReader.
USING tablescope.Preferences.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.Theme:

    DEFINE PRIVATE VARIABLE oPreferences AS Preferences NO-UNDO.
    DEFINE PRIVATE VARIABLE oToolTip     AS ToolTip     NO-UNDO.
    DEFINE PRIVATE VARIABLE oLight       AS JsonObject  NO-UNDO.
    DEFINE PRIVATE VARIABLE oDark        AS JsonObject  NO-UNDO.

    DEFINE PUBLIC PROPERTY TextFont    AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY StrongFont  AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY HeadingFont AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY FixedFont   AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY BrandFont   AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY TotalFont   AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY IconFont    AS Font NO-UNDO GET. PRIVATE SET.
    /* For the table in a narrow window */
    DEFINE PUBLIC PROPERTY SmallFixedFont  AS Font NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY SmallStrongFont AS Font NO-UNDO GET. PRIVATE SET.

    /* Every theme needs all of these */
    DEFINE PUBLIC STATIC PROPERTY ColorNames AS CHARACTER NO-UNDO
        INITIAL "background,surface,text,muted,border,accent,primary,primary-text,secondary,secondary-text,input,~
warning,warning-text,danger,danger-text,bar,disabled,selected,row-pinned,row-warning,~
row-critical,cell-warning,cell-critical,cell-warning-text,cell-critical-text,large-updates,~
stripe-reads,stripe-creates,stripe-updates,stripe-deletes,reads,creates,updates,deletes,total,~
header,header-brand,header-text"
        GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC Theme ( INPUT poPreferences AS Preferences ):
        ASSIGN
            oPreferences            = poPreferences
            oToolTip                = NEW ToolTip()
            oLight                  = LoadTheme("light")
            oDark                   = LoadTheme("dark")
            THIS-OBJECT:IconFont    = CreateFont("Segoe MDL2 Assets", 10.5, FontStyle:Regular)
            THIS-OBJECT:TextFont    = CreateFont("Segoe UI", 9.75, FontStyle:Regular)
            THIS-OBJECT:StrongFont  = CreateFont("Segoe UI", 9.75, FontStyle:Bold)
            THIS-OBJECT:HeadingFont = CreateFont("Segoe UI", 15, FontStyle:Bold)
            THIS-OBJECT:FixedFont   = CreateFont("Consolas", 9.75, FontStyle:Regular)
            THIS-OBJECT:BrandFont   = CreateFont("Consolas", 12, FontStyle:Bold)
            THIS-OBJECT:TotalFont   = CreateFont("Consolas", 16, FontStyle:Bold)
            THIS-OBJECT:SmallFixedFont  = CreateFont("Consolas", 9, FontStyle:Regular)
            THIS-OBJECT:SmallStrongFont = CreateFont("Segoe UI", 8.25, FontStyle:Bold).
    END CONSTRUCTOR.

    /* Whether the current theme is a dark one, for what Windows draws itself */
    DEFINE PUBLIC PROPERTY IsDark AS LOGICAL NO-UNDO
        GET():
            RETURN GetCurrent():GetLogical("dark").
        END GET.

    /* The names are in the files in tablescope/themes. A name that ends in -text is for a text on the colour before it */
    METHOD PUBLIC Color GetColor ( INPUT pcName AS CHARACTER ):

        DEFINE VARIABLE cColor AS CHARACTER NO-UNDO.

        cColor = JsonReader:GetText(GetCurrent():GetJsonObject("colors"), pcName).
        IF cColor EQ ? THEN
            UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("The theme &1 has no colour &2", GetCurrent():GetCharacter("name"), pcName), 0).
        RETURN ColorTranslator:FromHtml(cColor).

    END METHOD.

    /* What stands in front of a marked value in a narrow window. Blank for no severity */
    METHOD PUBLIC CHARACTER GetSign ( INPUT pcSeverity AS CHARACTER ):
        DEFINE VARIABLE cSign AS CHARACTER NO-UNDO.
        IF pcSeverity EQ "" THEN RETURN "".
        cSign = JsonReader:GetText(GetCurrent():GetJsonObject("signs"), pcSeverity).
        IF cSign EQ ? THEN
            UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("The theme &1 has no sign for &2", GetCurrent():GetCharacter("name"), pcSeverity), 0).
        RETURN cSign.
    END METHOD.

    METHOD PRIVATE JsonObject GetCurrent():
        RETURN (IF oPreferences:DarkMode THEN oDark ELSE oLight).
    END METHOD.

    METHOD PRIVATE JsonObject LoadTheme ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
        cFile = SEARCH("tablescope/themes/" + pcName + ".json").
        IF cFile EQ ? THEN
            UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("The file tablescope/themes/&1.json is missing.", pcName), 0).
        RETURN ReadTheme(cFile).
    END METHOD.

    /* Checks everything now, so that a mistake in the file does not show up later. Says which file it is in */
    METHOD PUBLIC STATIC JsonObject ReadTheme ( INPUT pcFile AS CHARACTER ):

        DEFINE VARIABLE oTheme    AS JsonObject NO-UNDO.
        DEFINE VARIABLE cNames    AS CHARACTER  NO-UNDO EXTENT.
        DEFINE VARIABLE cWhere    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE oColors   AS JsonObject NO-UNDO.
        DEFINE VARIABLE oSigns    AS JsonObject NO-UNDO.
        DEFINE VARIABLE cWarning  AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cCritical AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER    NO-UNDO.

        oTheme = CAST(NEW ObjectModelParser():ParseFile(pcFile), JsonObject).
        IF JsonReader:GetText(oTheme, "name") EQ ? OR JsonReader:GetFlag(oTheme, "dark") EQ ?
            OR NOT VALID-OBJECT(JsonReader:GetObject(oTheme, "signs")) OR NOT VALID-OBJECT(JsonReader:GetObject(oTheme, "colors")) THEN
            UNDO, THROW NEW Progress.Lang.AppError("It needs a name, dark, signs and colors.", 0).
        ASSIGN
            oColors = oTheme:GetJsonObject("colors")
            oSigns  = oTheme:GetJsonObject("signs")
            cNames  = oColors:GetNames().
        DO i = 1 TO EXTENT(cNames):
            cWhere = SUBSTITUTE("&1: ", cNames[i]).
            ColorTranslator:FromHtml(oColors:GetCharacter(cNames[i])).
        END.
        cWhere = "".
        DO i = 1 TO NUM-ENTRIES(ColorNames):
            IF JsonReader:GetText(oColors, ENTRY(i, ColorNames)) EQ ? OR JsonReader:GetText(oColors, ENTRY(i, ColorNames)) EQ "" THEN
                UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("The colour &1 is missing.", ENTRY(i, ColorNames)), 0).
        END.
        ASSIGN
            cWarning  = JsonReader:GetText(oSigns, "warning")
            cCritical = JsonReader:GetText(oSigns, "critical").
        /* Not everybody can tell the colours apart. Unknown makes the condition unknown, which is refused too */
        IF (cWarning GT "" AND cCritical GT "" AND cWarning NE cCritical) EQ TRUE THEN.
        ELSE
            UNDO, THROW NEW Progress.Lang.AppError("It needs two different signs, for warning and critical.", 0).
        RETURN oTheme.

        CATCH oError AS Progress.Lang.Error:
            UNDO, THROW NEW Progress.Lang.AppError(SUBSTITUTE("The theme &1 cannot be used. &2&3", pcFile, cWhere, oError:GetMessage(1)), 0).
        END CATCH.

    END METHOD.

    /* pcStyle is text, muted, heading, strong, header-brand, header-text or the metric of a total */
    METHOD PUBLIC Label CreateLabel ( INPUT pcText AS CHARACTER, INPUT pcStyle AS CHARACTER ):

        DEFINE VARIABLE oLabel AS Label NO-UNDO.

        oLabel = NEW Label().
        ASSIGN
            oLabel:AutoSize    = TRUE
            /* An ampersand would mark a shortcut key */
            oLabel:UseMnemonic = FALSE
            oLabel:Text        = pcText
            oLabel:Tag         = BOX(pcStyle)
            oLabel:Margin      = NEW Padding(0, 0, 0, 4).
        CASE pcStyle:
            WHEN "heading"      THEN oLabel:Font = THIS-OBJECT:HeadingFont.
            WHEN "strong"       THEN oLabel:Font = THIS-OBJECT:StrongFont.
            WHEN "reads" OR WHEN "creates" OR WHEN "updates" OR WHEN "deletes" THEN
                oLabel:Font = THIS-OBJECT:TotalFont.
            WHEN "header-brand" THEN oLabel:Font = THIS-OBJECT:BrandFont.
            OTHERWISE                oLabel:Font = THIS-OBJECT:TextFont.
        END CASE.
        RETURN oLabel.

    END METHOD.

    /* pcStyle is primary, secondary, tab or input */
    METHOD PUBLIC Button CreateButton ( INPUT pcText AS CHARACTER, INPUT pcName AS CHARACTER, INPUT pcStyle AS CHARACTER ):

        DEFINE VARIABLE oButton AS Button NO-UNDO.

        oButton = NEW Button().
        ASSIGN
            oButton:AutoSize     = TRUE
            oButton:AutoSizeMode = AutoSizeMode:GrowAndShrink
            oButton:MinimumSize  = NEW Size(80, 30)
            oButton:Padding      = NEW Padding(8, 2, 8, 2)
            oButton:Margin       = NEW Padding(0, 0, 6, 0)
            oButton:FlatStyle    = FlatStyle:Flat
            oButton:Font         = THIS-OBJECT:TextFont
            oButton:Name         = pcName
            oButton:Text         = pcText
            oButton:Tag          = BOX(pcStyle).
        IF pcStyle EQ "tab" THEN oButton:FlatAppearance:BorderSize = 0.
        oButton:Paint:Subscribe(OnButtonPaint).
        RETURN oButton.

    END METHOD.

    /* .NET writes the text of a disabled button in a colour that nobody can read on a dark one.
       DrawString is what it uses for the others. With TextRenderer, the text would move when a button is disabled */
    METHOD PRIVATE VOID OnButtonPaint ( INPUT poSender AS System.Object, INPUT poArgs AS PaintEventArgs ):

        DEFINE VARIABLE oButton AS Button       NO-UNDO.
        DEFINE VARIABLE oInside AS Rectangle    NO-UNDO.
        DEFINE VARIABLE oBrush  AS SolidBrush   NO-UNDO.
        DEFINE VARIABLE oFormat AS StringFormat NO-UNDO.
        DEFINE VARIABLE oPlace  AS RectangleF   NO-UNDO.
        DEFINE VARIABLE iWidth  AS INTEGER      NO-UNDO.
        DEFINE VARIABLE oText   AS System.Object NO-UNDO.
        DEFINE VARIABLE oSize   AS SizeF        NO-UNDO.
        DEFINE VARIABLE oArguments AS System.Array NO-UNDO.

        oButton = CAST(poSender, Button).
        IF oButton:Enabled THEN RETURN.
        ASSIGN
            oInside = NEW Rectangle(2, 2, oButton:Width - 4, oButton:Height - 4)
            oBrush  = NEW SolidBrush(oButton:BackColor).
        poArgs:Graphics:FillRectangle(oBrush, oInside).
        oBrush:Dispose().
        ASSIGN
            oBrush                = NEW SolidBrush(GetColor("disabled"))
            oFormat               = NEW StringFormat()
            oFormat:LineAlignment = StringAlignment:Center
            oFormat:HotkeyPrefix  = System.Drawing.Text.HotkeyPrefix:Hide.
        /* .NET centres the width in whole pixels, so the format cannot do it */
        ASSIGN
            oArguments = System.Array:CreateInstance(System.Type:GetType("System.Object"), 2)
            oText      = oButton:GetType():GetProperty("Text"):GetValue(oButton).
        oArguments:SetValue(oText, 0).
        oArguments:SetValue(oButton:Font, 1).
        oSize  = CAST(CallGraphics(poArgs:Graphics, "MeasureString", oArguments), SizeF).
        iWidth = System.Convert:ToInt32(System.Math:Ceiling(System.Convert:ToDouble(oSize:Width))).
        oPlace = NEW RectangleF(System.Convert:ToSingle(TRUNCATE((oButton:Width - iWidth + 3) / 2, 0)), System.Convert:ToSingle(oInside:Y),
                     System.Convert:ToSingle(iWidth + 1), System.Convert:ToSingle(oInside:Height)).
        oArguments = System.Array:CreateInstance(System.Type:GetType("System.Object"), 5).
        oArguments:SetValue(oText, 0).
        oArguments:SetValue(oButton:Font, 1).
        oArguments:SetValue(oBrush, 2).
        oArguments:SetValue(oPlace, 3).
        oArguments:SetValue(oFormat, 4).
        CallGraphics(poArgs:Graphics, "DrawString", oArguments).
        oFormat:Dispose().
        oBrush:Dispose().

    END METHOD.

    /* For a text that may be a symbol, which must not become a CHARACTER. See ShowSymbol */
    METHOD PRIVATE System.Object CallGraphics ( INPUT poGraphics AS Graphics, INPUT pcMethod AS CHARACTER, INPUT poArguments AS System.Array ):
        RETURN poGraphics:GetType():InvokeMember(pcMethod, System.Reflection.BindingFlags:InvokeMethod, ?, poGraphics,
            CAST(poArguments, "System.Object[]")).
    END METHOD.

    /* A tick box for a dark table. Those of .NET are white, or take the colour of the row */
    METHOD PUBLIC VOID PaintBox ( INPUT poGraphics AS Graphics, INPUT poCell AS Rectangle, INPUT plTicked AS LOGICAL ):

        DEFINE VARIABLE oBox   AS Rectangle  NO-UNDO.
        DEFINE VARIABLE oBrush AS SolidBrush NO-UNDO.
        DEFINE VARIABLE oLine   AS Pen        NO-UNDO.

        ASSIGN
            oBox   = NEW Rectangle(poCell:X + INTEGER(TRUNCATE((poCell:Width - 14) / 2, 0)),
                         poCell:Y + INTEGER(TRUNCATE((poCell:Height - 14) / 2, 0)), 13, 13)
            oBrush = NEW SolidBrush(GetColor(IF plTicked THEN "accent" ELSE "input"))
            oLine   = NEW Pen(GetColor(IF plTicked THEN "accent" ELSE "muted")).
        poGraphics:FillRectangle(oBrush, oBox).
        poGraphics:DrawRectangle(oLine, oBox).
        oLine:Dispose().
        IF plTicked THEN DO:
            oLine = NEW Pen(GetColor("background"), System.Convert:ToSingle(2)).
            poGraphics:DrawLine(oLine, oBox:X + 3, oBox:Y + 7, oBox:X + 5, oBox:Y + 9).
            poGraphics:DrawLine(oLine, oBox:X + 5, oBox:Y + 9, oBox:X + 10, oBox:Y + 4).
            oLine:Dispose().
        END.
        oBrush:Dispose().

    END METHOD.

    /* Next to the heading of the sorted column. Seven pixels wide and four high */
    METHOD PUBLIC VOID PaintArrow ( INPUT poGraphics AS Graphics, INPUT piLeft AS INTEGER, INPUT piTop AS INTEGER, INPUT plDown AS LOGICAL ):
        DEFINE VARIABLE oBrush AS SolidBrush NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER    NO-UNDO.
        oBrush = NEW SolidBrush(GetColor("muted")).
        DO i = 0 TO 3:
            poGraphics:FillRectangle(oBrush, piLeft + i, piTop + (IF plDown THEN i ELSE 3 - i), 7 - 2 * i, 1).
        END.
        oBrush:Dispose().
    END METHOD.

    /* Beside a table that opens to its indexes: to the right, or down when it is open. About as large as the arrow */
    METHOD PUBLIC VOID PaintChevron ( INPUT poGraphics AS Graphics, INPUT piLeft AS INTEGER, INPUT piMiddle AS INTEGER, INPUT plOpen AS LOGICAL ):
        DEFINE VARIABLE oBrush AS SolidBrush NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER    NO-UNDO.
        IF plOpen THEN DO:
            PaintArrow(poGraphics, piLeft, piMiddle - 2, TRUE).
            RETURN.
        END.
        oBrush = NEW SolidBrush(GetColor("muted")).
        DO i = 0 TO 3:
            poGraphics:FillRectangle(oBrush, piLeft + 2 + i, piMiddle - 3 + i, 1, 7 - 2 * i).
        END.
        oBrush:Dispose().
    END METHOD.

    /* The title bar belongs to Windows, which has to be asked for a dark one */
    METHOD PUBLIC VOID PrepareWindow ( INPUT poWindow AS Form ):
        poWindow:Load:Subscribe(OnWindowLoad).
    END METHOD.

    METHOD PRIVATE VOID OnWindowLoad ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        PaintTitle(CAST(poSender, Form)).
    END METHOD.

    METHOD PUBLIC VOID PaintTitle ( INPUT poWindow AS Form ):
        RUN tablescope/ui/dark-title.p (poWindow:Handle:ToInt64(), THIS-OBJECT:IsDark).
        /* Windows before 10 cannot do it, and the app does not need it */
        CATCH oError AS Progress.Lang.Error:
        END CATCH.
    END METHOD.

    /* A small button with a symbol. pcText is its tooltip, its name for screen readers, and its text if the font is missing.
       The symbols are in the font of Windows 10 and later, by their number:
       https://learn.microsoft.com/windows/apps/design/style/segoe-ui-symbol-font */
    METHOD PUBLIC Button CreateIconButton ( INPUT piSymbol AS INTEGER, INPUT pcText AS CHARACTER, INPUT pcName AS CHARACTER,
        INPUT pcStyle AS CHARACTER ):

        DEFINE VARIABLE oButton AS Button NO-UNDO.

        oButton = CreateButton(pcText, pcName, pcStyle).
        ASSIGN
            oButton:Padding        = NEW Padding(0)
            oButton:Margin         = NEW Padding(0, 0, 3, 0)
            oButton:MinimumSize    = NEW Size(32, 28).
        SetIcon(oButton, piSymbol, pcText).
        RETURN oButton.

    END METHOD.

    METHOD PUBLIC VOID SetIcon ( INPUT poButton AS ButtonBase, INPUT piSymbol AS INTEGER, INPUT pcText AS CHARACTER ):
        poButton:AccessibleName = pcText.
        oToolTip:SetToolTip(poButton, pcText).
        /* .NET takes another font if this one is missing */
        IF piSymbol GT 0 AND THIS-OBJECT:IconFont:Name EQ "Segoe MDL2 Assets" THEN DO:
            poButton:Font = THIS-OBJECT:IconFont.
            ShowSymbol(poButton, piSymbol).
        END.
        ELSE
            poButton:Text = pcText.
    END METHOD.

    /* The symbol must not become a CHARACTER. Only sessions with UTF-8 have it, and the app also runs in those of other apps */
    METHOD PRIVATE VOID ShowSymbol ( INPUT poButton AS ButtonBase, INPUT piSymbol AS INTEGER ):
        DEFINE VARIABLE oArguments AS System.Array  NO-UNDO.
        DEFINE VARIABLE oSymbol    AS System.Object NO-UNDO.
        oArguments = System.Array:CreateInstance(System.Type:GetType("System.Object"), 1).
        oArguments:SetValue(BOX(piSymbol), 0).
        oSymbol = System.Type:GetType("System.Char"):GetMethod("ConvertFromUtf32"):Invoke(?, CAST(oArguments, "System.Object[]")).
        poButton:GetType():GetProperty("Text"):SetValue(poButton, oSymbol).
    END METHOD.

    /* A column of controls, or a row if plRow. Grows with its contents */
    METHOD PUBLIC FlowLayoutPanel CreateStack ( INPUT plRow AS LOGICAL, INPUT pcStyle AS CHARACTER ):

        DEFINE VARIABLE oStack AS FlowLayoutPanel NO-UNDO.

        oStack = NEW FlowLayoutPanel().
        ASSIGN
            oStack:AutoSize      = TRUE
            oStack:AutoSizeMode  = AutoSizeMode:GrowAndShrink
            oStack:FlowDirection = (IF plRow THEN FlowDirection:LeftToRight ELSE FlowDirection:TopDown)
            oStack:WrapContents  = FALSE
            oStack:Margin        = NEW Padding(0)
            oStack:Tag           = BOX(pcStyle).
        RETURN oStack.

    END METHOD.

    /* A drop-down list. pcDescription is for screen readers */
    METHOD PUBLIC ComboBox CreateList ( INPUT pcName AS CHARACTER, INPUT pcDescription AS CHARACTER, INPUT piWidth AS INTEGER ):

        DEFINE VARIABLE oBox AS ComboBox NO-UNDO.

        oBox = NEW ComboBox().
        ASSIGN
            oBox:Name           = pcName
            oBox:AccessibleName = pcDescription
            oBox:DropDownStyle  = ComboBoxStyle:DropDownList
            oBox:FlatStyle      = FlatStyle:Flat
            oBox:Font           = THIS-OBJECT:TextFont
            oBox:Width          = piWidth
            oBox:Margin         = NEW Padding(0, 2, 8, 2)
            oBox:Tag            = BOX("input").
        RETURN oBox.

    END METHOD.

    /* For controls that are docked at the top, where the last one added is the first one on screen */
    METHOD PUBLIC STATIC VOID OrderTabs ( INPUT poParent AS Control ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 0 TO poParent:Controls:Count - 1:
            poParent:Controls[i]:TabIndex = poParent:Controls:Count - 1 - i.
        END.
    END METHOD.

    /* The controls of poParent in the order they were added, for KeepOrder */
    METHOD PUBLIC STATIC Control EXTENT GetOrder ( INPUT poParent AS Control ):
        DEFINE VARIABLE oOrder AS Control NO-UNDO EXTENT.
        DEFINE VARIABLE i      AS INTEGER NO-UNDO.
        EXTENT(oOrder) = poParent:Controls:Count.
        DO i = 1 TO EXTENT(oOrder):
            oOrder[i] = poParent:Controls[i - 1].
        END.
        RETURN oOrder.
    END METHOD.

    /* .NET moves a control in front of the others when it is shown for the first time, and docked controls change places then.
       To be called after showing controls */
    METHOD PUBLIC STATIC VOID KeepOrder ( INPUT poParent AS Control, INPUT poOrder AS Control EXTENT ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 1 TO EXTENT(poOrder):
            IF poParent:Controls:GetChildIndex(poOrder[i]) NE i - 1 THEN
                poParent:Controls:SetChildIndex(poOrder[i], i - 1).
        END.
    END METHOD.

    METHOD PUBLIC VOID PaintAll ( INPUT poControl AS Control ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        PaintControl(poControl).
        DO i = 0 TO poControl:Controls:Count - 1:
            PaintAll(poControl:Controls[i]).
        END.
    END METHOD.

    METHOD PRIVATE VOID PaintControl ( INPUT poControl AS Control ):

        DEFINE VARIABLE cStyle  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE oButton AS Button    NO-UNDO.
        DEFINE VARIABLE oToggle AS CheckBox  NO-UNDO.

        IF NOT VALID-OBJECT(poControl:Tag) THEN RETURN.
        cStyle = UNBOX(poControl:Tag).

        CASE cStyle:
            WHEN "background" OR WHEN "surface" OR WHEN "bar" OR WHEN "header" OR WHEN "border" THEN
                poControl:BackColor = GetColor(cStyle).
            WHEN "warning" OR WHEN "danger" THEN
                ASSIGN
                    poControl:BackColor = GetColor(cStyle)
                    poControl:ForeColor = GetColor(cStyle + "-text").
            WHEN "toggle" THEN DO:
                ASSIGN
                    poControl:BackColor = GetColor("secondary")
                    poControl:ForeColor = GetColor("secondary-text")
                    oToggle             = CAST(poControl, CheckBox).
                ASSIGN
                    oToggle:FlatAppearance:BorderColor      = GetColor("border")
                    oToggle:FlatAppearance:CheckedBackColor = GetColor("selected").
            END.
            WHEN "input" THEN DO:
                ASSIGN
                    poControl:BackColor = GetColor("input")
                    poControl:ForeColor = GetColor("text").
                /* The flat one has no border, and the normal one is white in dark mode too */
                IF TYPE-OF(poControl, ComboBox) THEN
                    CAST(poControl, ComboBox):FlatStyle = (IF THIS-OBJECT:IsDark THEN FlatStyle:Flat ELSE FlatStyle:Standard).
            END.
            WHEN "heading" OR WHEN "strong" THEN
                poControl:ForeColor = GetColor("text").
            WHEN "primary" OR WHEN "secondary" OR WHEN "tab" OR WHEN "current-tab" OR WHEN "header-button" THEN DO:
                oButton = CAST(poControl, Button).
                CASE cStyle:
                    WHEN "tab"           THEN ASSIGN oButton:BackColor = GetColor("surface") oButton:ForeColor = GetColor("muted").
                    WHEN "current-tab"   THEN ASSIGN oButton:BackColor = GetColor("surface") oButton:ForeColor = GetColor("accent").
                    WHEN "header-button" THEN ASSIGN oButton:BackColor = GetColor("header")  oButton:ForeColor = GetColor("header-text").
                    OTHERWISE ASSIGN oButton:BackColor = GetColor(cStyle) oButton:ForeColor = GetColor(cStyle + "-text").
                END CASE.
                oButton:FlatAppearance:BorderColor = GetColor("border").
            END.
            WHEN "bar-reads" OR WHEN "bar-creates" OR WHEN "bar-updates" OR WHEN "bar-deletes" THEN
                poControl:BackColor = GetColor("stripe-" + ENTRY(2, cStyle, "-")).
            WHEN "updates" THEN
                poControl:ForeColor = GetColor("large-updates").
            WHEN "reads" OR WHEN "creates" OR WHEN "deletes" OR
            WHEN "text" OR WHEN "muted" OR WHEN "danger-text" OR WHEN "warning-text" OR WHEN "header-brand" OR WHEN "header-text" THEN
                poControl:ForeColor = GetColor(cStyle).
        END CASE.

    END METHOD.

    METHOD PRIVATE Font CreateFont ( INPUT pcName AS CHARACTER, INPUT pdeSize AS DECIMAL, INPUT poStyle AS FontStyle ):
        RETURN NEW Font(pcName, System.Convert:ToSingle(pdeSize), poStyle).
    END METHOD.

END CLASS.
