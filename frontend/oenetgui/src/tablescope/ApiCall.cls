/* One request to a server */

USING Progress.Json.ObjectModel.JsonObject.
USING Progress.Json.ObjectModel.ObjectModelParser.
USING System.Net.DownloadStringCompletedEventArgs.
USING System.Net.HttpWebResponse.
USING System.Net.WebClient.
USING System.Net.WebException.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.ApiCall:

    DEFINE PRIVATE VARIABLE oClient  AS WebClient                  NO-UNDO.
    DEFINE PRIVATE VARIABLE oTimer   AS System.Windows.Forms.Timer NO-UNDO.
    DEFINE PRIVATE VARIABLE oRequest AS Request                    NO-UNDO.
    DEFINE PRIVATE VARIABLE oHandler AS IReplyHandler              NO-UNDO.
    /* Made at the start, because its class may no longer be found if the app was closed meanwhile */
    DEFINE PRIVATE VARIABLE oTimeout AS Reply                      NO-UNDO.

    CONSTRUCTOR PUBLIC ApiCall
        ( INPUT pcUrl       AS CHARACTER,
          INPUT piTimeoutMs AS INTEGER,
          INPUT poRequest   AS Request,
          INPUT poHandler   AS IReplyHandler ):

        ASSIGN
            oRequest = poRequest
            oHandler = poHandler
            oTimeout = NEW Reply(poRequest, "timeout", 0)
            oClient  = NEW WebClient()
            oTimer   = NEW System.Windows.Forms.Timer().
        oClient:Encoding = System.Text.Encoding:UTF8.
        oClient:DownloadStringCompleted:Subscribe(OnCompleted).
        oTimer:Interval = piTimeoutMs.
        oTimer:Tick:Subscribe(OnTimeout).
        oTimer:Start().
        oClient:DownloadStringAsync(NEW System.Uri(pcUrl)).

    END CONSTRUCTOR.

    /* The only reason to cancel is that the time is up */
    METHOD PRIVATE VOID OnTimeout ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        oTimer:Stop().
        oClient:CancelAsync().
    END METHOD.

    METHOD PRIVATE VOID OnCompleted ( INPUT poSender AS System.Object, INPUT poArgs AS DownloadStringCompletedEventArgs ):

        DEFINE VARIABLE oReply AS Reply NO-UNDO.

        oTimer:Stop().
        oTimer:Dispose().
        oClient:DownloadStringCompleted:Unsubscribe(OnCompleted).

        IF poArgs:Cancelled THEN
            oReply = oTimeout.
        ELSE IF VALID-OBJECT(poArgs:Error) THEN
            oReply = DescribeError(poArgs:Error).
        ELSE
            oReply = ParseBody(poArgs).

        oClient:Dispose().
        oHandler:HandleReply(oReply).

    END METHOD.

    METHOD PRIVATE Reply DescribeError ( INPUT poError AS System.Exception ):

        DEFINE VARIABLE oResponse AS HttpWebResponse NO-UNDO.

        IF TYPE-OF(poError, WebException) AND TYPE-OF(CAST(poError, WebException):Response, HttpWebResponse) THEN DO:
            oResponse = CAST(CAST(poError, WebException):Response, HttpWebResponse).
            RETURN NEW Reply(oRequest, "http", System.Convert:ToInt32(oResponse:StatusCode)).
        END.
        RETURN NEW Reply(oRequest, "unreachable", 0).

    END METHOD.

    METHOD PRIVATE Reply ParseBody ( INPUT poArgs AS DownloadStringCompletedEventArgs ):

        DEFINE VARIABLE lcBody AS LONGCHAR NO-UNDO.

        /* The parser only takes UTF, which the session of another app may not use */
        FIX-CODEPAGE(lcBody) = "UTF-8".
        lcBody = poArgs:Result.
        RETURN NEW Reply(oRequest, CAST(NEW ObjectModelParser():Parse(lcBody), JsonObject)).

        CATCH oError AS Progress.Lang.Error:
            RETURN NEW Reply(oRequest, "invalid", 0).
        END CATCH.

    END METHOD.

END CLASS.
