/* Loads the activity of the chosen database, by hand or at an interval, and keeps the rows to show */

USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Monitor IMPLEMENTS IReplyHandler:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}

    DEFINE PRIVATE VARIABLE oServers     AS Servers       NO-UNDO.
    DEFINE PRIVATE VARIABLE oSelection   AS Selection     NO-UNDO.
    DEFINE PRIVATE VARIABLE oPreferences AS Preferences   NO-UNDO.
    DEFINE PRIVATE VARIABLE oFinder      AS ISourceFinder NO-UNDO.
    DEFINE PRIVATE VARIABLE oActivity    AS Activity      NO-UNDO.

    /* These go up with every request, so that replies to earlier ones can be ignored */
    DEFINE PRIVATE VARIABLE iSessionsAttempt AS INTEGER   NO-UNDO.
    DEFINE PRIVATE VARIABLE iStatsAttempt    AS INTEGER   NO-UNDO.
    DEFINE PRIVATE VARIABLE lLoadingSessions AS LOGICAL   NO-UNDO.
    DEFINE PRIVATE VARIABLE lLoadingStats    AS LOGICAL   NO-UNDO.
    /* Only the list of sessions, so Loading does not count it */
    DEFINE PRIVATE VARIABLE lLoadingList     AS LOGICAL   NO-UNDO.
    /* The start of the session that was asked for */
    DEFINE PRIVATE VARIABLE cAskedStart      AS CHARACTER NO-UNDO.
    /* What the activity is of */
    DEFINE PRIVATE VARIABLE cShown           AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE dtNextRefresh    AS DATETIME  NO-UNDO INITIAL ?.

    DEFINE PUBLIC EVENT Changed SIGNATURE VOID ().

    DEFINE PUBLIC PROPERTY View  AS TableView  NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Marks AS TableMarks NO-UNDO GET. PRIVATE SET.

    /* The rows are older than the last attempt to refresh them */
    DEFINE PUBLIC PROPERTY Stale        AS LOGICAL   NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY ErrorMessage AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* ? while auto-refresh is off */
    DEFINE PUBLIC PROPERTY SecondsUntilRefresh AS INTEGER NO-UNDO INITIAL ? GET. PRIVATE SET.

    DEFINE PUBLIC PROPERTY Loading AS LOGICAL NO-UNDO
        GET():
            RETURN lLoadingSessions OR lLoadingStats.
        END GET.
    /* False until the first data is there. Zeros would look like no activity */
    DEFINE PUBLIC PROPERTY HasData AS LOGICAL NO-UNDO
        GET():
            RETURN oActivity:LastUpdated NE "".
        END GET.
    DEFINE PUBLIC PROPERTY LastUpdated AS CHARACTER NO-UNDO
        GET():
            RETURN oActivity:LastUpdated.
        END GET.
    /* Set if the database started counting again, until the next reset */
    DEFINE PUBLIC PROPERTY RestartedAt AS CHARACTER NO-UNDO
        GET():
            RETURN oActivity:RestartedAt.
        END GET.

    CONSTRUCTOR PUBLIC Monitor
        ( INPUT poServers     AS Servers,
          INPUT poSelection   AS Selection,
          INPUT poPreferences AS Preferences,
          INPUT poMarks       AS TableMarks,
          INPUT poFinder      AS ISourceFinder ):
        ASSIGN
            oServers          = poServers
            oSelection        = poSelection
            oPreferences      = poPreferences
            oFinder           = poFinder
            oActivity         = NEW Activity()
            THIS-OBJECT:Marks = poMarks
            THIS-OBJECT:View  = NEW TableView().
    END CONSTRUCTOR.

    /* The screen opens */
    METHOD PUBLIC VOID Open():
        THIS-OBJECT:View:GoToPage(1).
        ScheduleRefresh().
        Refresh().
    END METHOD.

    /* The screen closes. The baselines stay, for when the user returns to the same database */
    METHOD PUBLIC VOID CloseScreen():
        ASSIGN
            iSessionsAttempt                = iSessionsAttempt + 1
            lLoadingSessions                = FALSE
            lLoadingList                    = FALSE
            dtNextRefresh                   = ?
            THIS-OBJECT:SecondsUntilRefresh = ?.
    END METHOD.

    /* The app closes */
    METHOD PUBLIC VOID Close():
        CloseScreen().
        ASSIGN
            iStatsAttempt = iStatsAttempt + 1
            lLoadingStats = FALSE.
    END METHOD.

    METHOD PUBLIC VOID Refresh():
        ClearIfOther().
        IF oServers:ActiveId EQ ? OR oSelection:DatabaseId EQ ? THEN DO:
            THIS-OBJECT:ErrorMessage = "Select a server and database before loading monitor data.".
            Changed:Publish().
            RETURN.
        END.
        /* The sessions come first, because the selected one may have ended */
        ASSIGN
            iSessionsAttempt = iSessionsAttempt + 1
            lLoadingList     = FALSE
            lLoadingSessions = TRUE.
        Changed:Publish().
        Send(NEW Request("sessions", oSelection:DatabaseId, ?, iSessionsAttempt)).
    END METHOD.

    /* Only the list of sessions, for a user who is about to look at it */
    METHOD PUBLIC VOID LoadSessionList():
        IF lLoadingSessions OR lLoadingList OR oServers:ActiveId EQ ? OR oSelection:DatabaseId EQ ? THEN RETURN.
        ASSIGN
            iSessionsAttempt = iSessionsAttempt + 1
            lLoadingList     = TRUE.
        Send(NEW Request("sessions", oSelection:DatabaseId, ?, iSessionsAttempt)).
    END METHOD.

    /* The user wants it now, so the next automatic one comes a whole interval later */
    METHOD PUBLIC VOID RefreshNow():
        ScheduleRefresh().
        Refresh().
    END METHOD.

    METHOD PUBLIC VOID ResetBaseline():
        oActivity:ResetBaseline().
        UpdateView().
    END METHOD.

    /* ? for all sessions */
    METHOD PUBLIC VOID ChooseSession ( INPUT piSessionId AS INT64 ):
        oSelection:SelectSession(piSessionId).
        Refresh().
    END METHOD.

    METHOD PUBLIC VOID ChooseWindow ( INPUT pcWindow AS CHARACTER ):
        oPreferences:SetComparisonWindow(pcWindow).
        IF pcWindow EQ "since_last_refresh" THEN oPreferences:SetHideInactive(TRUE).
        THIS-OBJECT:View:GoToPage(1).
        UpdateView().
    END METHOD.

    METHOD PUBLIC VOID HideInactive ( INPUT plHide AS LOGICAL ):
        oPreferences:SetHideInactive(plHide).
        THIS-OBJECT:View:GoToPage(1).
        UpdateView().
    END METHOD.

    METHOD PUBLIC VOID ChooseRefreshInterval ( INPUT piSeconds AS INTEGER ):
        oPreferences:SetRefreshInterval(piSeconds).
        ScheduleRefresh().
        Changed:Publish().
    END METHOD.

    /* The rows as shown, on all pages */
    METHOD PUBLIC LONGCHAR BuildCsv():
        THIS-OBJECT:View:GetAllRows(OUTPUT TABLE ttRow).
        RETURN CsvExport:BuildCsv(INPUT TABLE ttRow).
    END METHOD.

    METHOD PUBLIC CHARACTER BuildExportName():
        RETURN CsvExport:BuildFileName(oServers:GetName(oServers:ActiveId), oSelection:DatabaseId, oPreferences:ComparisonWindow,
            oSelection:SessionId, THIS-OBJECT:LastUpdated, THIS-OBJECT:Stale).
    END METHOD.

    /* After every change of the view or the marks */
    METHOD PUBLIC VOID UpdateView():
        THIS-OBJECT:View:Update(oActivity, THIS-OBJECT:Marks, oPreferences).
        Changed:Publish().
    END METHOD.

    /* To be called every second, with the current time. Looks at the clock instead of counting, because timers can be late */
    METHOD PUBLIC VOID Tick ( INPUT pdtNow AS DATETIME ):
        IF dtNextRefresh EQ ? THEN RETURN.
        THIS-OBJECT:SecondsUntilRefresh = INTEGER(ROUND(INTERVAL(dtNextRefresh, pdtNow, "milliseconds") / 1000, 0)).
        IF THIS-OBJECT:SecondsUntilRefresh LE 0 THEN DO:
            ASSIGN
                dtNextRefresh                   = ADD-INTERVAL(pdtNow, oPreferences:RefreshInterval, "seconds")
                THIS-OBJECT:SecondsUntilRefresh = oPreferences:RefreshInterval.
            AutoRefresh().
        END.
        Changed:Publish().
    END METHOD.

    /* The current time. The tests replace it */
    METHOD PROTECTED DATETIME GetNow():
        RETURN NOW.
    END METHOD.

    METHOD PUBLIC VOID HandleReply ( INPUT poReply AS Reply ):

        IF poReply:Asked:Kind EQ "stats" THEN DO:
            IF poReply:Asked:Attempt EQ iStatsAttempt THEN HandleStats(poReply).
            RETURN.
        END.

        IF poReply:Asked:Attempt NE iSessionsAttempt THEN RETURN.
        IF lLoadingList THEN DO:
            lLoadingList = FALSE.
            HandleSessionList(poReply).
            RETURN.
        END.
        lLoadingSessions = FALSE.
        /* If they cannot be loaded, the current list stays */
        IF poReply:Succeeded THEN
            oSelection:SetSessions(JsonReader:GetArray(poReply:Body, "sessions")).
        ClearIfOther().
        IF NOT poReply:Succeeded AND oSelection:SessionId NE ? THEN
            /* It may have ended, and its number may belong to someone else now */
            Reject("Could not check that the selected session is still connected, so its activity was not refreshed.").
        ELSE
            RefreshStats().

    END METHOD.

    /* If it cannot be loaded, the current list stays */
    METHOD PRIVATE VOID HandleSessionList ( INPUT poReply AS Reply ):
        IF NOT poReply:Succeeded THEN RETURN.
        oSelection:SetSessions(JsonReader:GetArray(poReply:Body, "sessions")).
        /* The selected session has ended, so all sessions are shown now */
        IF oSelection:Version NE cShown THEN
            RefreshStats().
        ELSE
            Changed:Publish().
    END METHOD.

    METHOD PRIVATE VOID AutoRefresh():
        /* A new refresh replaces the one in progress, so a slow server would never get to answer */
        IF THIS-OBJECT:Loading THEN RETURN.
        IF oSelection:SessionId EQ ? THEN
            RefreshStats().
        ELSE
            Refresh().
    END METHOD.

    METHOD PRIVATE VOID RefreshStats():
        ClearIfOther().
        ASSIGN
            iStatsAttempt            = iStatsAttempt + 1
            lLoadingStats            = TRUE
            cAskedStart              = oSelection:SessionStart
            THIS-OBJECT:ErrorMessage = "".
        Changed:Publish().
        Send(NEW Request("stats", oSelection:DatabaseId, oSelection:SessionId, iStatsAttempt)).
    END METHOD.

    METHOD PRIVATE VOID HandleStats ( INPUT poReply AS Reply ):

        DEFINE VARIABLE cStart AS CHARACTER NO-UNDO.

        lLoadingStats = FALSE.
        IF NOT poReply:Succeeded THEN DO:
            Reject("Could not refresh table activity data. " + poReply:DescribeFailure()).
            RETURN.
        END.

        cStart = JsonReader:GetText(poReply:Body, "session_started_at").
        IF poReply:Asked:SessionId NE ? AND cStart NE ? AND cAskedStart NE ? AND cStart NE cAskedStart THEN DO:
            Reject("The selected session has ended, and its number belongs to another one now.").
            RETURN.
        END.

        IF NOT TakeCounters(poReply:Body) THEN DO:
            Reject("Could not refresh table activity data. " + NEW Reply(poReply:Asked, "invalid", 0):DescribeFailure()).
            RETURN.
        END.
        THIS-OBJECT:Stale = FALSE.
        UpdateView().

    END METHOD.

    /* Returns false if the answer is damaged. Apart from the rest, so that an error of a window does not look like one of the server */
    METHOD PRIVATE LOGICAL TakeCounters ( INPUT poBody AS JsonObject ):
        oActivity:SetCounters(poBody).
        RETURN TRUE.
        CATCH oError AS Progress.Lang.Error:
            RETURN FALSE.
        END CATCH.
    END METHOD.

    /* Keeps the last data as stale, because newer data is not there or may be of something else */
    METHOD PRIVATE VOID Reject ( INPUT pcMessage AS CHARACTER ):
        ASSIGN
            iStatsAttempt            = iStatsAttempt + 1
            lLoadingStats            = FALSE
            THIS-OBJECT:Stale        = TRUE
            THIS-OBJECT:ErrorMessage = pcMessage.
        Changed:Publish().
    END METHOD.

    /* The data belongs to another server, database or session after a change of the selection */
    METHOD PRIVATE VOID ClearIfOther():
        IF oSelection:Version EQ cShown THEN RETURN.
        oActivity:Clear().
        ASSIGN
            cShown                   = oSelection:Version
            iStatsAttempt            = iStatsAttempt + 1
            lLoadingStats            = FALSE
            THIS-OBJECT:Stale        = FALSE
            THIS-OBJECT:ErrorMessage = "".
        UpdateView().
    END METHOD.

    METHOD PRIVATE VOID ScheduleRefresh():
        IF oPreferences:RefreshInterval EQ 0 THEN
            ASSIGN
                dtNextRefresh                   = ?
                THIS-OBJECT:SecondsUntilRefresh = ?.
        ELSE
            ASSIGN
                dtNextRefresh                   = ADD-INTERVAL(GetNow(), oPreferences:RefreshInterval, "seconds")
                THIS-OBJECT:SecondsUntilRefresh = oPreferences:RefreshInterval.
    END METHOD.

    METHOD PRIVATE VOID Send ( INPUT poRequest AS Request ):
        oFinder:FindSource(oServers:ActiveId):Send(poRequest, THIS-OBJECT).
    END METHOD.

END CLASS.
