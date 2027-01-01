/* Finds and presses what a user sees */

USING System.Reflection.BindingFlags.
USING System.Windows.Forms.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS Windows:

    METHOD PUBLIC STATIC VOID PressIn ( INPUT poWindow AS Control, INPUT pcName AS CHARACTER ):
        CAST(FindControl(poWindow, pcName), Button):PerformClick().
    END METHOD.

    /* The visible one with this name */
    METHOD PUBLIC STATIC Control FindControl ( INPUT poWindow AS Control, INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oFound AS "System.Windows.Forms.Control[]" NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER NO-UNDO.
        oFound = poWindow:Controls:Find(pcName, TRUE).
        DO i = 0 TO oFound:Length - 1:
            IF CAST(oFound:GetValue(i), Control):Visible THEN
                RETURN CAST(oFound:GetValue(i), Control).
        END.
        UNDO, THROW NEW Progress.Lang.AppError("There is no visible control " + pcName, 0).
    END METHOD.

    /* Lets the timers of the windows run */
    METHOD PUBLIC STATIC VOID WaitSeconds ( INPUT piSeconds AS INTEGER ):
        DEFINE VARIABLE dtEnd AS DATETIME NO-UNDO.
        dtEnd = ADD-INTERVAL(NOW, piSeconds, "seconds").
        DO WHILE NOW LT dtEnd:
            PROCESS EVENTS.
            System.Threading.Thread:Sleep(50).
        END.
    END METHOD.

    METHOD PUBLIC STATIC LOGICAL ShowsText ( INPUT poControl AS Control, INPUT pcText AS CHARACTER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        IF NOT poControl:Visible THEN RETURN FALSE.
        IF poControl:Text EQ pcText THEN RETURN TRUE.
        DO i = 0 TO poControl:Controls:Count - 1:
            IF ShowsText(poControl:Controls[i], pcText) THEN RETURN TRUE.
        END.
        RETURN FALSE.
    END METHOD.

    /* On the screen */
    METHOD PUBLIC STATIC INTEGER GetTop ( INPUT poWindow AS Control, INPUT pcName AS CHARACTER ):
        RETURN GetPlace(poWindow, pcName):Y.
    END METHOD.

    METHOD PUBLIC STATIC System.Drawing.Rectangle GetPlace ( INPUT poWindow AS Control, INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE oControl AS Control NO-UNDO.
        oControl = FindControl(poWindow, pcName).
        RETURN oControl:RectangleToScreen(oControl:ClientRectangle).
    END METHOD.

    /* The first visible control that reaches beyond the right side of what it is in, or blank */
    METHOD PUBLIC STATIC CHARACTER FindCutOff ( INPUT poControl AS Control ):
        DEFINE VARIABLE oChild AS Control   NO-UNDO.
        DEFINE VARIABLE cFound AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        DO i = 0 TO poControl:Controls:Count - 1:
            oChild = poControl:Controls[i].
            IF NOT oChild:Visible THEN NEXT.
            IF oChild:Right GT poControl:ClientSize:Width THEN
                RETURN SUBSTITUTE("&1 '&2' ends at &3 of &4", oChild:Name, oChild:Text, oChild:Right, poControl:ClientSize:Width).
            cFound = FindCutOff(oChild).
            IF cFound NE "" THEN RETURN cFound.
        END.
        RETURN "".
    END METHOD.

    /* .NET refuses dialogs if there is no desktop, as over SSH. It asks only once whether there is one, so change the answer */
    METHOD PUBLIC STATIC VOID AllowDialogs():
        DEFINE VARIABLE lAsked AS LOGICAL                    NO-UNDO.
        DEFINE VARIABLE oField AS System.Reflection.FieldInfo NO-UNDO.
        lAsked = SystemInformation:UserInteractive.
        oField = Progress.Util.TypeHelper:GetType("System.Windows.Forms.SystemInformation"):GetField("isUserInteractive",
            CAST(Progress.Util.EnumHelper:Or(BindingFlags:Static, BindingFlags:NonPublic), BindingFlags)).
        oField:SetValue(?, BOX(TRUE)).
    END METHOD.

END CLASS.
