/* A client with activity that the tests know. -param has a path. The program writes <path>.ready, with its session number, when
   it has connected. When <path>.change is there, it creates 5 records, updates 2 and deletes 1, and writes <path>.changed. Then
   the same with <path>.read and <path>.done, for reading the other 4 records 3 times. It ends as soon as <path>.stop is there */

DEFINE VARIABLE i AS INTEGER NO-UNDO.

/* Renamed when complete, so that the tests never read an empty file */
PROCEDURE Report:
    DEFINE INPUT PARAMETER pcEnding AS CHARACTER NO-UNDO.

    FIND FIRST _MyConnection NO-LOCK.
    FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Usr = _MyConnection._MyConn-UserId.
    OUTPUT TO VALUE(SESSION:PARAMETER + ".tmp").
    PUT UNFORMATTED _Connect._Connect-Id.
    OUTPUT CLOSE.
    OS-RENAME VALUE(SESSION:PARAMETER + ".tmp") VALUE(SESSION:PARAMETER + pcEnding).
END PROCEDURE.

/* Ends by itself after a minute, in case the tests could not say so */
PROCEDURE WaitFor:
    DEFINE INPUT PARAMETER pcEnding AS CHARACTER NO-UNDO.

    DEFINE VARIABLE iWait AS INTEGER NO-UNDO.

    DO iWait = 1 TO 600:
        FILE-INFO:FILE-NAME = SESSION:PARAMETER + pcEnding.
        IF FILE-INFO:FULL-PATHNAME NE ? THEN RETURN.
        FILE-INFO:FILE-NAME = SESSION:PARAMETER + ".stop".
        IF FILE-INFO:FULL-PATHNAME NE ? THEN QUIT.
        PAUSE 0.1 NO-MESSAGE.
    END.
END PROCEDURE.

RUN Report(".ready").
RUN WaitFor(".change").
DO i = 1 TO 5 TRANSACTION:
    CREATE customer.
    customer.name = "client".
    RELEASE customer.
END.
i = 0.
FOR EACH customer EXCLUSIVE-LOCK WHERE customer.name = "client" TRANSACTION:
    i = i + 1.
    IF i LE 2 THEN customer.name = "changed".
    IF i EQ 3 THEN DELETE customer.
END.
RUN Report(".changed").

RUN WaitFor(".read").
DO i = 1 TO 3:
    FOR EACH customer NO-LOCK:
    END.
END.
RUN Report(".done").

RUN WaitFor(".stop").

QUIT.
