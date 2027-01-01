/* Starts the app. Can be run with its full path from any session, because it adds its own folder to the PROPATH.
   Must not use classes of the app itself: they would be needed before they can be found */

BLOCK-LEVEL ON ERROR UNDO, THROW.

DEFINE VARIABLE lFirst AS LOGICAL   NO-UNDO.
DEFINE VARIABLE cAdded AS CHARACTER NO-UNDO.

IF SEARCH("tablescope/start.r") = ? AND SEARCH("tablescope/start.p") = ? THEN RUN AddOwnFolder (OUTPUT cAdded).
/* Another program that runs this one goes on when the window is closed */
lFirst = PROGRAM-NAME(2) EQ ?.
RUN tablescope/start.p (lFirst, cAdded).
IF lFirst THEN QUIT.

/* At the end, so that the files of the other app in the session are still found first */
PROCEDURE AddOwnFolder:
    DEFINE OUTPUT PARAMETER pcAdded AS CHARACTER NO-UNDO.
    DEFINE VARIABLE cFile AS CHARACTER NO-UNDO.
    cFile = REPLACE(THIS-PROCEDURE:FILE-NAME, "~\", "/").
    FILE-INFO:FILE-NAME = SUBSTRING(cFile, 1, R-INDEX(cFile, "/")).
    IF FILE-INFO:FULL-PATHNAME EQ ? THEN RETURN.
    PROPATH = PROPATH + "," + FILE-INFO:FULL-PATHNAME.
    /* As OpenEdge writes it */
    pcAdded = ENTRY(NUM-ENTRIES(PROPATH), PROPATH).
END PROCEDURE.
