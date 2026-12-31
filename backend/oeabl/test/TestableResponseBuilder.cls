/* Changes what happens while the counters are read */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestableResponseBuilder INHERITS api.ResponseBuilder:

    /* How often the statistics are reset: once after each time that the last reset is asked for */
    DEFINE PUBLIC PROPERTY Resets AS INTEGER NO-UNDO
        GET.
        SET.
    DEFINE PUBLIC PROPERTY SessionEnds AS LOGICAL NO-UNDO
        GET.
        SET.

    METHOD OVERRIDE PROTECTED DATETIME-TZ GetCountingSince ( INPUT pcDbId AS CHARACTER ):
        IF THIS-OBJECT:Resets GT 0 THEN DO:
            THIS-OBJECT:Resets = THIS-OBJECT:Resets - 1.
            RETURN ADD-INTERVAL(SUPER:GetCountingSince(pcDbId), -1 - THIS-OBJECT:Resets, "hours").
        END.
        RETURN SUPER:GetCountingSince(pcDbId).
    END METHOD.

    METHOD OVERRIDE PROTECTED DATETIME-TZ GetSessionStart ( INPUT pcDbId AS CHARACTER, INPUT piSessionId AS INTEGER ):
        RETURN (IF THIS-OBJECT:SessionEnds THEN ? ELSE SUPER:GetSessionStart(pcDbId, piSessionId)).
    END METHOD.

END CLASS.
