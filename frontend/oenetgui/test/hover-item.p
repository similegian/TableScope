/* Selects an item of an open list as the mouse does: without an event. A class cannot call a DLL itself */

DEFINE INPUT PARAMETER piList AS INT64   NO-UNDO.
DEFINE INPUT PARAMETER piItem AS INTEGER NO-UNDO.

DEFINE VARIABLE iResult AS INT64 NO-UNDO.

/* 334 is CB_SETCURSEL */
RUN SendMessageW (piList, 334, piItem, 0, OUTPUT iResult).

PROCEDURE SendMessageW EXTERNAL "user32.dll" PERSISTENT:
    DEFINE INPUT  PARAMETER hwnd    AS INT64.
    DEFINE INPUT  PARAMETER msg     AS LONG.
    DEFINE INPUT  PARAMETER wparam  AS INT64.
    DEFINE INPUT  PARAMETER lparam  AS INT64.
    DEFINE RETURN PARAMETER lresult AS INT64.
END PROCEDURE.
