/* Asks Windows for a dark or light title bar. A class cannot call a DLL itself */

DEFINE INPUT PARAMETER piWindow AS INT64   NO-UNDO.
DEFINE INPUT PARAMETER plDark   AS LOGICAL NO-UNDO.

DEFINE VARIABLE iResult AS INTEGER NO-UNDO.

/* 20 is DWMWA_USE_IMMERSIVE_DARK_MODE */
RUN DwmSetWindowAttribute (piWindow, 20, (IF plDark THEN 1 ELSE 0), 4, OUTPUT iResult).

PROCEDURE DwmSetWindowAttribute EXTERNAL "dwmapi.dll" PERSISTENT:
    DEFINE INPUT  PARAMETER hwnd        AS INT64.
    DEFINE INPUT  PARAMETER dwAttribute AS LONG.
    DEFINE INPUT  PARAMETER pvAttribute AS HANDLE TO LONG.
    DEFINE INPUT  PARAMETER cbAttribute AS LONG.
    DEFINE RETURN PARAMETER hresult     AS LONG.
END PROCEDURE.
