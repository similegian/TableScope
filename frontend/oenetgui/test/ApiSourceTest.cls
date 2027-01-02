/* Against a small HTTP server on this computer */

USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING System.Net.Sockets.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS ApiSourceTest IMPLEMENTS IReplyHandler:

    DEFINE PRIVATE VARIABLE oListener AS TcpListener NO-UNDO.
    DEFINE PRIVATE VARIABLE oSource   AS ApiSource   NO-UNDO.
    DEFINE PRIVATE VARIABLE oReply    AS Reply       NO-UNDO.
    DEFINE PRIVATE VARIABLE cAsked    AS CHARACTER   NO-UNDO.
    DEFINE PRIVATE VARIABLE oWindow   AS System.Windows.Forms.Form NO-UNDO.

    @Setup.
    METHOD PUBLIC VOID SetUp():
        oReply    = ?.
        oWindow   = NEW System.Windows.Forms.Form().
        oListener = NEW TcpListener(System.Net.IPAddress:Loopback, 0).
        oListener:Start().
        oSource = NEW ApiSource("http://127.0.0.1:" + STRING(CAST(oListener:LocalEndpoint, System.Net.IPEndPoint):Port) + "/base/").
    END METHOD.

    @TearDown.
    METHOD PUBLIC VOID CleanUp():
        oListener:Stop().
        oWindow:Dispose().
    END METHOD.

    METHOD PUBLIC VOID HandleReply ( INPUT poReply AS Reply ):
        oReply = poReply.
        System.Windows.Forms.Application:ExitThread().
    END METHOD.

    @Test.
    METHOD PUBLIC VOID ReadsAnAnswer():
        oSource:Send(NEW Request("health", ?, ?, 4), THIS-OBJECT).
        Assert:IsFalse(VALID-OBJECT(oReply)).
        Answer("200 OK", '~{"version":"1"~}').
        Assert:Equals("ok", oReply:Outcome).
        Assert:Equals("1", oReply:Body:GetCharacter("version")).
        Assert:Equals(4, oReply:Asked:Attempt).
        Assert:IsTrue(cAsked BEGINS "GET /base/api/health HTTP").
    END METHOD.

    /* The build runs this class with and without UTF-8 */
    @Test.
    METHOD PUBLIC VOID ReadsAccentsInEveryCodePage():
        DEFINE VARIABLE cName AS CHARACTER NO-UNDO.
        cName = "Caf" + CHR(233, SESSION:CPINTERNAL, "ISO8859-1").
        oSource:Send(NEW Request("health", ?, ?, 1), THIS-OBJECT).
        Answer("200 OK", '~{"label":"' + cName + '"~}').
        Assert:Equals("ok", oReply:Outcome).
        Assert:Equals(cName, oReply:Body:GetCharacter("label")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksForOneSession():
        oSource:Send(NEW Request("stats", "sales", 12, 1), THIS-OBJECT).
        Answer("200 OK", '~{~}').
        Assert:IsTrue(cAsked BEGINS "GET /base/api/databases/sales/stats?session_id=12 HTTP").
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsHttpErrors():
        oSource:Send(NEW Request("databases", ?, ?, 1), THIS-OBJECT).
        Answer("404 Not Found", '~{"error":"x"~}').
        Assert:Equals("http", oReply:Outcome).
        Assert:Equals(404, oReply:HttpStatus).
        Assert:Equals("The server does not know this address or database (404).", oReply:DescribeFailure()).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesWhatIsNotJson():
        oSource:Send(NEW Request("health", ?, ?, 1), THIS-OBJECT).
        Answer("200 OK", "<html></html>").
        Assert:Equals("invalid", oReply:Outcome).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID RefusesAList():
        oSource:Send(NEW Request("health", ?, ?, 1), THIS-OBJECT).
        Answer("200 OK", "[1]").
        Assert:Equals("invalid", oReply:Outcome).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID GivesUpAfterAWhile():
        oSource:TimeoutMs = 300.
        oSource:Send(NEW Request("health", ?, ?, 1), THIS-OBJECT).
        WaitForReply().
        Assert:Equals("timeout", oReply:Outcome).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID TellsThatNobodyAnswers():
        oListener:Stop().
        oSource:Send(NEW Request("health", ?, ?, 1), THIS-OBJECT).
        WaitForReply().
        Assert:Equals("unreachable", oReply:Outcome).
    END METHOD.

    METHOD PRIVATE VOID Answer ( INPUT pcStatus AS CHARACTER, INPUT pcBody AS CHARACTER ):

        DEFINE VARIABLE oClient AS TcpClient              NO-UNDO.
        DEFINE VARIABLE oReader AS System.IO.StreamReader NO-UNDO.
        DEFINE VARIABLE oWriter AS System.IO.StreamWriter NO-UNDO.
        DEFINE VARIABLE cLine   AS CHARACTER              NO-UNDO.
        DEFINE VARIABLE cEnd    AS CHARACTER              NO-UNDO.

        cEnd    = CHR(13) + CHR(10).
        oClient = oListener:AcceptTcpClient().
        oReader = NEW System.IO.StreamReader(oClient:GetStream()).
        cAsked  = oReader:ReadLine().
        cLine   = cAsked.
        DO WHILE cLine NE ? AND cLine NE "":
            cLine = oReader:ReadLine().
        END.
        oWriter = NEW System.IO.StreamWriter(oClient:GetStream()).
        oWriter:Write("HTTP/1.1 " + pcStatus + cEnd + "Content-Type: application/json" + cEnd + "Connection: close" + cEnd
            + "Content-Length: " + STRING(System.Text.Encoding:UTF8:GetByteCount(pcBody)) + cEnd + cEnd + pcBody).
        oWriter:Flush().
        oClient:Close().
        WaitForReply().

    END METHOD.

    /* In the message loop of .NET, as in the app */
    METHOD PRIVATE VOID WaitForReply():
        DEFINE VARIABLE oGuard AS System.Windows.Forms.Timer NO-UNDO.
        oGuard = NEW System.Windows.Forms.Timer().
        oGuard:Interval = 8000.
        oGuard:Tick:Subscribe(GiveUp).
        oGuard:Start().
        WAIT-FOR System.Windows.Forms.Application:Run().
        oGuard:Dispose().
        IF NOT VALID-OBJECT(oReply) THEN
            UNDO, THROW NEW Progress.Lang.AppError("No reply", 0).
    END METHOD.

    METHOD PRIVATE VOID GiveUp ( INPUT poSender AS System.Object, INPUT poArgs AS System.EventArgs ):
        System.Windows.Forms.Application:ExitThread().
    END METHOD.

    @Test.
    METHOD PUBLIC VOID AsksForIndexes():
        DEFINE VARIABLE oSource AS ApiSource NO-UNDO.
        oSource = NEW ApiSource("http://alpha:3001/").
        Assert:Equals("http://alpha:3001/api/databases/sales/indexes", oSource:BuildUrl(NEW Request("indexes", "sales", ?, 1))).
        Assert:Equals("http://alpha:3001/api/databases/sales/stats?indexes=true",
            oSource:BuildUrl(NEW Request("stats", "sales", ?, 1, TRUE))).
        Assert:Equals("http://alpha:3001/api/databases/sales/stats?session_id=7&indexes=true",
            oSource:BuildUrl(NEW Request("baseline", "sales", 7, 1, TRUE))).
        Assert:Equals("http://alpha:3001/api/databases/sales/stats", oSource:BuildUrl(NEW Request("stats", "sales", ?, 1, FALSE))).
    END METHOD.

END CLASS.
