/* Numbers and dates as text, in the user's regional format. Times are always in 24 hours, which takes less space */

USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Formatter:

    /* Zero is a dash */
    METHOD PUBLIC STATIC CHARACTER FormatCell ( INPUT piValue AS INT64 ):
        RETURN (IF piValue EQ 0 THEN "-" ELSE System.String:Format("~{0:N0~}", piValue)).
    END METHOD.

    /* 1,234 or 10.5K or 2.3M */
    METHOD PUBLIC STATIC CHARACTER FormatSummary ( INPUT piValue AS INT64 ):
        IF piValue LT 10000 THEN
            RETURN System.String:Format("~{0:N0~}", piValue).
        RETURN (IF piValue LT 1000000
                THEN System.String:Format("~{0:N1~}K", piValue / 1000)
                ELSE System.String:Format("~{0:N1~}M", piValue / 1000000)).
    END METHOD.

    /* A time from a server, in the user's time zone. One that cannot be read is returned unchanged */
    METHOD PUBLIC STATIC CHARACTER FormatTimestamp ( INPUT pcTimestamp AS CHARACTER ):
        RETURN FormatMoment(pcTimestamp, "~{0:d~} ~{0:HH:mm:ss~}").
    END METHOD.

    /* The same without the date */
    METHOD PUBLIC STATIC CHARACTER FormatTime ( INPUT pcTimestamp AS CHARACTER ):
        RETURN FormatMoment(pcTimestamp, "~{0:HH:mm:ss~}").
    END METHOD.

    METHOD PRIVATE STATIC CHARACTER FormatMoment ( INPUT pcTimestamp AS CHARACTER, INPUT pcFormat AS CHARACTER ):

        DEFINE VARIABLE oMoment AS System.DateTimeOffset NO-UNDO.

        /* .NET also reads other text as a date, for example only a time */
        IF NOT System.Text.RegularExpressions.Regex:IsMatch(pcTimestamp, "^\d~{4~}-\d~{2~}-\d~{2~}T\d~{2~}:\d~{2~}") THEN
            RETURN pcTimestamp.
        oMoment = System.DateTimeOffset:Parse(pcTimestamp, System.Globalization.CultureInfo:InvariantCulture).
        oMoment = oMoment:ToLocalTime().
        RETURN System.String:Format(pcFormat, oMoment).

        CATCH oError AS Progress.Lang.Error:
            RETURN pcTimestamp.
        END CATCH.

    END METHOD.

    METHOD PUBLIC STATIC CHARACTER FormatSession ( INPUT poSession AS JsonObject ):

        DEFINE VARIABLE cUser    AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cAddress AS CHARACTER NO-UNDO.

        ASSIGN
            cUser    = JsonReader:GetText(poSession, "username")
            cAddress = JsonReader:GetText(poSession, "client_address").
        IF cUser EQ ? OR TRIM(cUser) EQ "" THEN cUser = "unknown user".
        /* The address tells apart sessions that share a user name */
        RETURN STRING(JsonReader:GetCount(poSession, "session_id")) + " - " + cUser
            + (IF cAddress EQ ? OR cAddress EQ "" THEN "" ELSE " - " + cAddress).

    END METHOD.

    METHOD PUBLIC STATIC CHARACTER FormatWindow ( INPUT pcWindow AS CHARACTER ):
        CASE pcWindow:
            WHEN "since_reset"          THEN RETURN "Since Reset".
            WHEN "since_database_start" THEN RETURN "Since Database Start".
            OTHERWISE                        RETURN "Since Last Refresh".
        END CASE.
    END METHOD.

    METHOD PUBLIC STATIC CHARACTER FormatAutoRefresh ( INPUT piInterval AS INTEGER, INPUT piSecondsLeft AS INTEGER ):
        IF piInterval EQ 0 THEN
            RETURN "Auto-refresh off".
        RETURN SUBSTITUTE("Auto-refresh every &1s", piInterval)
            + (IF piSecondsLeft EQ ? THEN "" ELSE SUBSTITUTE(", next in &1s", piSecondsLeft)).
    END METHOD.

END CLASS.
