/* Another session that stays connected while a test looks at its activity. -param has the path of two files: it creates
   <path>.ready, with its session number, when its activity is done, and ends when <path>.stop is there */

DEFINE VARIABLE i AS INTEGER NO-UNDO.

DO i = 1 TO 5 TRANSACTION:
    CREATE customer.
    customer.name = "other session".
    RELEASE customer.
END.

FIND FIRST _MyConnection NO-LOCK.
FIND FIRST _Connect NO-LOCK WHERE _Connect._Connect-Usr = _MyConnection._MyConn-UserId.

/* Renamed when complete, so that the test never reads an empty file */
OUTPUT TO VALUE(SESSION:PARAMETER + ".tmp").
EXPORT _Connect._Connect-Id.
OUTPUT CLOSE.
OS-RENAME VALUE(SESSION:PARAMETER + ".tmp") VALUE(SESSION:PARAMETER + ".ready").

/* Ends by itself after a minute, in case the test could not say so */
DO i = 1 TO 60 WHILE SEARCH(SESSION:PARAMETER + ".stop") EQ ?:
    PAUSE 1 NO-MESSAGE.
END.

QUIT.
