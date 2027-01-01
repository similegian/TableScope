/* For errors that nobody expected. An error that leaves an event handler would close the app */

USING System.Windows.Forms.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.ErrorBox:

    /* So that it is there when it is needed, even if its folder is no longer in the PROPATH */
    METHOD PUBLIC STATIC VOID Load():
    END METHOD.

    METHOD PUBLIC STATIC VOID ShowError ( INPUT poError AS Progress.Lang.Error ):
        DEFINE VARIABLE cMessage AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cStack   AS CHARACTER NO-UNDO.

        /* The tests have nobody to answer a message */
        IF NOT SystemInformation:UserInteractive THEN
            UNDO, THROW poError.
        /* Errors of .NET have no call stack. One unknown part would make the whole text unknown */
        ASSIGN
            cMessage = poError:GetMessage(1)
            cStack   = poError:CallStack.
        IF cMessage EQ ? OR cMessage EQ "" THEN cMessage = poError:GetClass():TypeName.
        IF cStack EQ ? THEN cStack = "".
        MessageBox:Show("Something unexpected went wrong. You can go on, but what you just did may not have worked."
            + CHR(10) + CHR(10) + cMessage + CHR(10) + CHR(10) + cStack,
            "TableScope", MessageBoxButtons:OK, MessageBoxIcon:Error).
    END METHOD.

END CLASS.
