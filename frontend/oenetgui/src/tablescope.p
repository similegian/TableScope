/* Starts the app */

USING tablescope.App.
USING tablescope.Settings.
USING tablescope.ui.Announcer.
USING tablescope.ui.MainForm.

BLOCK-LEVEL ON ERROR UNDO, THROW.

DEFINE VARIABLE oForm AS MainForm NO-UNDO.

RUN LeaveOpenEdgeGroup.
Announcer:TurnOn().
oForm = NEW MainForm(NEW App(Settings:GetDefaultFile(), ?)).
WAIT-FOR System.Windows.Forms.Application:Run(oForm).
QUIT.

CATCH oError AS Progress.Lang.Error:
    MESSAGE "TableScope has to close." SKIP(1) oError:GetMessage(1) SKIP(1) oError:CallStack VIEW-AS ALERT-BOX ERROR TITLE "TableScope".
    QUIT.
END CATCH.

/* Otherwise the taskbar shows the icon of prowin.exe, and puts the app in one group with other OpenEdge apps.
   Has to run before the first window is there */
PROCEDURE LeaveOpenEdgeGroup:
    DEFINE VARIABLE cId     AS CHARACTER NO-UNDO INITIAL "TableScope".
    DEFINE VARIABLE mId     AS MEMPTR    NO-UNDO.
    DEFINE VARIABLE iChar   AS INTEGER   NO-UNDO.
    DEFINE VARIABLE iResult AS INTEGER   NO-UNDO.
    /* Windows wants two bytes for each character, and two zeros at the end */
    SET-SIZE(mId) = 2 * LENGTH(cId) + 2.
    DO iChar = 1 TO LENGTH(cId):
        PUT-SHORT(mId, 2 * iChar - 1) = ASC(SUBSTRING(cId, iChar, 1)).
    END.
    PUT-SHORT(mId, 2 * LENGTH(cId) + 1) = 0.
    RUN SetCurrentProcessExplicitAppUserModelID (mId, OUTPUT iResult).
    /* The app works without it */
    CATCH oError AS Progress.Lang.Error:
    END CATCH.
    FINALLY:
        SET-SIZE(mId) = 0.
    END FINALLY.
END PROCEDURE.

PROCEDURE SetCurrentProcessExplicitAppUserModelID EXTERNAL "shell32.dll":
    DEFINE INPUT  PARAMETER AppID   AS MEMPTR.
    DEFINE RETURN PARAMETER hresult AS LONG.
END PROCEDURE.
