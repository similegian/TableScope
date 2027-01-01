/* Opens the window. Run by tablescope.p */

USING tablescope.App.
USING tablescope.HostSession.
USING tablescope.Settings.
USING tablescope.ui.Announcer.
USING tablescope.ui.MainForm.

BLOCK-LEVEL ON ERROR UNDO, THROW.

/* False if another program in the session runs the app */
DEFINE INPUT PARAMETER plOwnSession  AS LOGICAL   NO-UNDO.
/* What tablescope.p added to the PROPATH, or blank */
DEFINE INPUT PARAMETER pcAddedFolder AS CHARACTER NO-UNDO.

DEFINE VARIABLE oForm    AS MainForm    NO-UNDO.
DEFINE VARIABLE oSession AS HostSession NO-UNDO.

/* It counts for the whole session, so also for the windows of the other program */
IF plOwnSession THEN RUN LeaveOpenEdgeGroup.
oSession = NEW HostSession(pcAddedFolder).
Announcer:TurnOn().
oForm = NEW MainForm(NEW App(Settings:GetDefaultFile(), ?)).
/* .NET allows only one event loop. If the other program has one, it serves this window too */
IF System.Windows.Forms.Application:MessageLoop THEN DO:
    oForm:HostSession = oSession.
    oForm:Show().
END.
ELSE DO:
    WAIT-FOR System.Windows.Forms.Application:Run(oForm).
    /* Not before, because a window that closes still needs its classes. A session of its own ends now anyway */
    IF NOT plOwnSession THEN oSession:Restore().
END.

CATCH oError AS Progress.Lang.Error:
    MESSAGE "TableScope has to close." SKIP(1) oError:GetMessage(1) SKIP(1) oError:CallStack VIEW-AS ALERT-BOX ERROR TITLE "TableScope".
    IF VALID-OBJECT(oSession) THEN oSession:Restore().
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
