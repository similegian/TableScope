USING OpenEdge.Core.Assert.
USING Progress.Json.ObjectModel.*.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS FormatterTest:

    DEFINE PRIVATE VARIABLE oApp AS TestApp NO-UNDO.

    @Test.
    METHOD PUBLIC VOID FormatsNumbers():
        Assert:Equals("-", Formatter:FormatCell(0)).
        Assert:Equals(System.String:Format("~{0:N0~}", 1234567), Formatter:FormatCell(1234567)).
        Assert:Equals("0", Formatter:FormatSummary(0)).
        Assert:Equals(System.String:Format("~{0:N0~}", 9999), Formatter:FormatSummary(9999)).
        Assert:Equals(System.String:Format("~{0:N1~}", 10.5) + "K", Formatter:FormatSummary(10500)).
        Assert:Equals(System.String:Format("~{0:N1~}", 2.3) + "M", Formatter:FormatSummary(2300000)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID FormatsTimes():
        DEFINE VARIABLE cLocal  AS CHARACTER             NO-UNDO.
        DEFINE VARIABLE oMoment AS System.DateTimeOffset NO-UNDO.
        /* Some time zones differ by half an hour */
        oMoment = NEW System.DateTimeOffset(2024, 3, 1, 14, 22, 5, System.TimeSpan:Zero).
        oMoment = oMoment:ToLocalTime().
        cLocal = Formatter:FormatTimestamp("2024-03-01T14:22:05.123Z").
        /* 24 hours, whatever the regional settings are */
        Assert:IsTrue(cLocal MATCHES "*2024 ..:..:05").
        Assert:Equals(oMoment:ToString("HH:mm:ss"), Formatter:FormatTime("2024-03-01T14:22:05.123Z")).
        Assert:Equals("table 1", Formatter:FormatTimestamp("table 1")).
        Assert:Equals("2024-99-01T14:22:05Z", Formatter:FormatTimestamp("2024-99-01T14:22:05Z")).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID DescribesSessions():
        DEFINE VARIABLE o AS JsonObject NO-UNDO.
        o = NEW JsonObject().
        o:Add("session_id", 7).
        o:AddNull("username").
        Assert:Equals("7 - unknown user", Formatter:FormatSession(o)).
        o:Set("username", "anna").
        o:Add("client_address", "10.0.0.1").
        Assert:Equals("7 - anna - 10.0.0.1", Formatter:FormatSession(o)).
    END METHOD.

    @Test.
    METHOD PUBLIC VOID DescribesAutoRefresh():
        Assert:Equals("Auto-refresh off", Formatter:FormatAutoRefresh(0, ?)).
        Assert:Equals("Auto-refresh every 5s, next in 3s", Formatter:FormatAutoRefresh(5, 3)).
    END METHOD.

END CLASS.
