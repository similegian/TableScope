/* What the app changes in its session, which may belong to another program. Puts it back at the end */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.HostSession:

    DEFINE PRIVATE VARIABLE cAddedFolder AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE iInterval    AS INTEGER   NO-UNDO.
    DEFINE PRIVATE VARIABLE lRestored    AS LOGICAL   NO-UNDO.

    /* pcAddedFolder is what tablescope.p added to the PROPATH, or blank */
    CONSTRUCTOR PUBLIC HostSession ( INPUT pcAddedFolder AS CHARACTER ):
        ASSIGN
            cAddedFolder = pcAddedFolder
            iInterval    = SESSION:MULTITASKING-INTERVAL
            /* Otherwise OpenEdge handles events of the window in the middle of the code. Each row is painted while the table is
               being filled, which is very slow, and closing the window during a refresh can fail */
            SESSION:MULTITASKING-INTERVAL = 0.
    END CONSTRUCTOR.

    /* Leaves alone what the other program has changed meanwhile */
    METHOD PUBLIC VOID Restore():
        IF lRestored THEN RETURN.
        lRestored = TRUE.
        IF SESSION:MULTITASKING-INTERVAL EQ 0 THEN SESSION:MULTITASKING-INTERVAL = iInterval.
        RemoveFolder().
    END METHOD.

    /* Only the last entry with this folder, which is the one that was added */
    METHOD PRIVATE VOID RemoveFolder():
        DEFINE VARIABLE cRest  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iFound AS INTEGER   NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        IF cAddedFolder EQ "" THEN RETURN.
        DO i = 1 TO NUM-ENTRIES(PROPATH):
            IF ENTRY(i, PROPATH) EQ cAddedFolder THEN iFound = i.
        END.
        IF iFound EQ 0 THEN RETURN.
        DO i = 1 TO NUM-ENTRIES(PROPATH):
            IF i NE iFound THEN cRest = cRest + "," + ENTRY(i, PROPATH).
        END.
        PROPATH = SUBSTRING(cRest, 2).
    END METHOD.

END CLASS.
