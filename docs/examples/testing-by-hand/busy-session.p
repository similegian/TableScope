/* A database session with steady activity, to watch in TableScope. It reads all customers every second until its window is
   closed, and changes nothing. Needs a copy of sports2020 with this logical name:
     prowin -p busy-session.p -db sports2020 -ld sports2020 -H localhost -S 20000 */

DEFINE VARIABLE iSession AS INTEGER NO-UNDO.
DEFINE VARIABLE iReads   AS INTEGER NO-UNDO LABEL "Customers read".
DEFINE VARIABLE lStop    AS LOGICAL NO-UNDO.

/* The number that TableScope shows is _Connect-Id, not the user number */
FIND FIRST sports2020._MyConnection NO-LOCK.
FIND FIRST sports2020._Connect NO-LOCK WHERE _Connect._Connect-Usr = _MyConnection._MyConn-UserId.
iSession = _Connect._Connect-Id.

FORM SKIP(1)
    "This is session" iSession NO-LABEL FORMAT ">>>>9" SKIP(1)
    iReads FORMAT ">>>,>>>,>>9" SKIP(1)
    "Close the window to end the session." SKIP(1)
    WITH FRAME fMain SIDE-LABELS WIDTH 60 THREE-D.

CURRENT-WINDOW:TITLE = SUBSTITUTE("Session &1", iSession).
ON WINDOW-CLOSE OF CURRENT-WINDOW DO:
    lStop = TRUE.
    APPLY "GO" TO FRAME fMain.
END.

DISPLAY iSession WITH FRAME fMain.
DO WHILE NOT lStop:
    FOR EACH sports2020.Customer NO-LOCK:
        iReads = iReads + 1.
    END.
    DISPLAY iReads WITH FRAME fMain.
    WAIT-FOR GO OF FRAME fMain PAUSE 1.
END.
QUIT.
