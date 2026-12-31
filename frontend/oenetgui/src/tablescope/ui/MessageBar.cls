/* A message above a screen, with up to two buttons. Hidden while there is nothing to say */

USING System.Windows.Forms.*.
USING tablescope.ui.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.MessageBar INHERITS Progress.Windows.UserControl:

    DEFINE PRIVATE VARIABLE oTheme  AS Theme           NO-UNDO.
    DEFINE PRIVATE VARIABLE oStack  AS FlowLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oButtons AS FlowLayoutPanel NO-UNDO.
    DEFINE PRIVATE VARIABLE oFirst  AS Button          NO-UNDO.
    DEFINE PRIVATE VARIABLE oSecond AS Button          NO-UNDO.
    DEFINE PRIVATE VARIABLE oText   AS Label           NO-UNDO.

    /* What was shown last, because the monitor updates its messages every second */
    DEFINE PRIVATE VARIABLE cShown  AS CHARACTER       NO-UNDO.

    /* Not announced to screen readers */
    DEFINE PUBLIC PROPERTY Quiet AS LOGICAL NO-UNDO GET. SET.

    DEFINE PUBLIC EVENT FirstChosen  SIGNATURE VOID ().
    DEFINE PUBLIC EVENT SecondChosen SIGNATURE VOID ().

    CONSTRUCTOR PUBLIC MessageBar ( INPUT poTheme AS Theme ):

        SUPER().
        ASSIGN
            oTheme   = poTheme
            /* Not what ShowMessage can be called with, so that the first call always counts */
            cShown   = ?
            oStack   = oTheme:CreateStack(FALSE, "")
            oButtons = oTheme:CreateStack(TRUE, "")
            oText    = oTheme:CreateLabel("", "")
            oFirst   = oTheme:CreateButton("", "first", "primary")
            oSecond  = oTheme:CreateButton("", "second", "secondary").
        oButtons:Controls:Add(oFirst).
        oButtons:Controls:Add(oSecond).
        oStack:Controls:Add(oText).
        oStack:Controls:Add(oButtons).
        oStack:Location = NEW System.Drawing.Point(12, 8).
        THIS-OBJECT:Controls:Add(oStack).
        ASSIGN
            THIS-OBJECT:Dock    = DockStyle:Top
            THIS-OBJECT:Visible = FALSE.
        oFirst:Click:Subscribe(OnFirst).
        oSecond:Click:Subscribe(OnSecond).

    END CONSTRUCTOR.

    /* pcStyle is surface, warning or danger. A button without a text is hidden. Without a message, everything is */
    METHOD PUBLIC VOID ShowMessage
        ( INPUT pcMessage AS CHARACTER,
          INPUT pcStyle   AS CHARACTER,
          INPUT pcFirst   AS CHARACTER,
          INPUT pcSecond  AS CHARACTER ):

        IF cShown EQ pcMessage + CHR(1) + pcStyle + CHR(1) + pcFirst + CHR(1) + pcSecond THEN RETURN.
        cShown = pcMessage + CHR(1) + pcStyle + CHR(1) + pcFirst + CHR(1) + pcSecond.

        IF pcMessage NE "" THEN DO:
            ASSIGN
                THIS-OBJECT:Tag            = BOX(pcStyle)
                THIS-OBJECT:AccessibleName = pcMessage
                THIS-OBJECT:AccessibleRole = (IF pcStyle EQ "surface" THEN AccessibleRole:StaticText ELSE AccessibleRole:Alert)
                oText:Tag                  = BOX(IF pcStyle EQ "surface" THEN "text" ELSE pcStyle + "-text")
                oText:Text                 = pcMessage
                oFirst:Text                = pcFirst
                oFirst:Visible             = pcFirst NE ""
                oSecond:Text               = pcSecond
                oSecond:Visible            = pcSecond NE ""
                oButtons:Visible           = pcFirst NE "" OR pcSecond NE "".
            oTheme:PaintAll(THIS-OBJECT).
            FitHeight().
        END.
        THIS-OBJECT:Visible = pcMessage NE "".
        IF pcMessage NE "" AND NOT THIS-OBJECT:Quiet THEN
            Announcer:Announce(THIS-OBJECT, pcMessage, pcStyle NE "surface").

    END METHOD.

    /* A long message continues on the next line */
    METHOD OVERRIDE PROTECTED VOID OnSizeChanged ( INPUT poArgs AS System.EventArgs ):
        SUPER:OnSizeChanged(poArgs).
        IF VALID-OBJECT(oStack) THEN FitHeight().
    END METHOD.

    METHOD PRIVATE VOID FitHeight():
        oText:MaximumSize  = NEW System.Drawing.Size(MAXIMUM(100, THIS-OBJECT:Width - 24), 0).
        THIS-OBJECT:Height = oStack:PreferredSize:Height + 16.
    END METHOD.

    METHOD PRIVATE VOID OnFirst ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        FirstChosen:Publish().
    END METHOD.

    METHOD PRIVATE VOID OnSecond ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        SecondChosen:Publish().
    END METHOD.

END CLASS.
