/* Starts the app */

USING tablescope.App.
USING tablescope.Settings.
USING tablescope.ui.Announcer.
USING tablescope.ui.MainForm.

BLOCK-LEVEL ON ERROR UNDO, THROW.

DEFINE VARIABLE oForm AS MainForm NO-UNDO.

Announcer:TurnOn().
oForm = NEW MainForm(NEW App(Settings:GetDefaultFile(), ?)).
WAIT-FOR System.Windows.Forms.Application:Run(oForm).
QUIT.

CATCH oError AS Progress.Lang.Error:
    MESSAGE "TableScope has to close." SKIP(1) oError:GetMessage(1) SKIP(1) oError:CallStack VIEW-AS ALERT-BOX ERROR TITLE "TableScope".
    QUIT.
END CATCH.
