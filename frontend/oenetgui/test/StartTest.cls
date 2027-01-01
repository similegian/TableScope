USING OpenEdge.Core.Assert.

BLOCK-LEVEL ON ERROR UNDO, THROW.

/* Runs the start file from a folder that is not in the PROPATH, with another procedure in place of the window */
CLASS StartTest:

    DEFINE PRIVATE VARIABLE cFolder  AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE cPropath AS CHARACTER NO-UNDO.

    @Setup.
    METHOD PUBLIC VOID CreateFolder():
        cPropath = PROPATH.
        cFolder = REPLACE(SESSION:TEMP-DIRECTORY, "~\", "/") + "tablescope-test-" + GUID.
        OS-CREATE-DIR VALUE(cFolder).
        OS-CREATE-DIR VALUE(cFolder + "/tablescope").
        OS-COPY VALUE(SEARCH("tablescope.r")) VALUE(cFolder + "/tablescope.r").
        OUTPUT TO VALUE(cFolder + "/tablescope/start.p").
        PUT UNFORMATTED "DEFINE INPUT PARAMETER plOwnSession AS LOGICAL NO-UNDO." SKIP
            "DEFINE INPUT PARAMETER pcAddedFolder AS CHARACTER NO-UNDO." SKIP
            "RETURN STRING(plOwnSession, 'own/other') + '|' + pcAddedFolder." SKIP.
        OUTPUT CLOSE.
    END METHOD.

    @TearDown.
    METHOD PUBLIC VOID DeleteFolder():
        PROPATH = cPropath.
        OS-DELETE VALUE(cFolder) RECURSIVE.
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AddsItsFolderOnceAndReturns():
        DEFINE VARIABLE oSession  AS tablescope.HostSession NO-UNDO.
        DEFINE VARIABLE cBefore   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cFirst    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cSecond   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cResult   AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cAgain    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cAfter    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cExpected AS CHARACTER NO-UNDO.

        PROPATH = SESSION:TEMP-DIRECTORY.
        cBefore = PROPATH.
        RUN VALUE(cFolder + "/tablescope.r").
        ASSIGN
            cResult = RETURN-VALUE
            cFirst  = PROPATH.
        RUN VALUE(REPLACE(cFolder, "/", "~\") + "~\tablescope.r").
        ASSIGN
            cAgain  = RETURN-VALUE
            cSecond = PROPATH.
        /* As the window does when it closes, after the other program has changed the PROPATH too */
        /* OpenEdge leaves out folders that are in it twice, so it has to write what is expected too */
        PROPATH = "first," + cBefore + ",last," + cPropath.
        cExpected = PROPATH.
        PROPATH = "first," + cFirst + ",last," + cPropath.
        oSession = NEW tablescope.HostSession(ENTRY(2, cResult, "|")).
        oSession:Restore().
        cAfter = PROPATH.
        PROPATH = cPropath.

        Assert:Equals("other|" + cFolder, REPLACE(cResult, "~\", "/")).
        /* It was there already, so it has to stay */
        Assert:Equals("other|", cAgain).
        Assert:Equals(cFolder + "," + REPLACE(cBefore, "~\", "/"), REPLACE(cFirst, "~\", "/")).
        Assert:Equals(cFirst, cSecond).
        Assert:Equals(cExpected, cAfter).
    END METHOD.

    /* With another interval, the window paints each row while the table is being filled */
    @Test.
    METHOD PUBLIC VOID TurnsMultitaskingOffMeanwhile():
        DEFINE VARIABLE oSession AS tablescope.HostSession NO-UNDO.
        DEFINE VARIABLE iBefore  AS INTEGER NO-UNDO.
        DEFINE VARIABLE iDuring  AS INTEGER NO-UNDO.
        DEFINE VARIABLE iAfter   AS INTEGER NO-UNDO.
        iBefore = SESSION:MULTITASKING-INTERVAL.
        SESSION:MULTITASKING-INTERVAL = 100.
        oSession = NEW tablescope.HostSession("").
        iDuring = SESSION:MULTITASKING-INTERVAL.
        oSession:Restore().
        iAfter = SESSION:MULTITASKING-INTERVAL.
        SESSION:MULTITASKING-INTERVAL = iBefore.
        Assert:Equals(0, iDuring).
        Assert:Equals(100, iAfter).
    END METHOD.

END CLASS.
