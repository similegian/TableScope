/* Tells screen readers what changed on screen. They do not notice it by themselves when the text of a label changes */

USING System.Windows.Forms.Automation.*.
USING System.Windows.Forms.Control.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ui.Announcer:

    /* What was announced last, for the tests */
    DEFINE PUBLIC STATIC PROPERTY LastText AS CHARACTER NO-UNDO GET. SET.

    /* Has to run before the first window is there. .NET leaves this off, because prowin.exe does not say that it knows new versions */
    METHOD PUBLIC STATIC VOID TurnOn():
        System.AppContext:SetSwitch("Switch.UseLegacyAccessibilityFeatures", FALSE).
        System.AppContext:SetSwitch("Switch.UseLegacyAccessibilityFeatures.2", FALSE).
        System.AppContext:SetSwitch("Switch.UseLegacyAccessibilityFeatures.3", FALSE).
    END METHOD.

    /* An important text is always read. Another one is dropped if a newer one comes before its turn */
    METHOD PUBLIC STATIC VOID Announce ( INPUT poControl AS Control, INPUT pcText AS CHARACTER, INPUT plImportant AS LOGICAL ):

        DEFINE VARIABLE lRaised AS LOGICAL NO-UNDO.

        IF NOT poControl:IsHandleCreated OR NOT poControl:Visible THEN RETURN.
        IF plImportant THEN
            lRaised = poControl:AccessibilityObject:RaiseAutomationNotification(
                AutomationNotificationKind:Other, AutomationNotificationProcessing:ImportantAll, pcText).
        ELSE
            lRaised = poControl:AccessibilityObject:RaiseAutomationNotification(
                AutomationNotificationKind:ActionCompleted, AutomationNotificationProcessing:MostRecent, pcText).
        IF lRaised THEN LastText = pcText.

        /* The app has to work without it, for example on an older Windows */
        CATCH oError AS Progress.Lang.Error:
            RETURN.
        END CATCH.

    END METHOD.

END CLASS.
