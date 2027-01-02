/* Loads the activity of the chosen database, by hand or at an interval, and keeps the rows to show */

USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Monitor IMPLEMENTS IReplyHandler:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}
    {tablescope/ttIndex.i &access="PRIVATE" &name="ttIndex"}
    {tablescope/ttIndex.i &access="PRIVATE" &name="ttReads"}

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
    DEFINE PRIVATE VARIABLE iIndexAttempt    AS INTEGER   NO-UNDO.
    DEFINE PRIVATE VARIABLE iBaselineAttempt AS INTEGER   NO-UNDO.
    DEFINE PRIVATE VARIABLE lLoadingIndexes  AS LOGICAL   NO-UNDO.
    /* The server and database that the indexes are of */
    DEFINE PRIVATE VARIABLE cIndexServer     AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE cIndexDatabase   AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE cOpenDatabase    AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE oIndexes         AS IndexList NO-UNDO.
    /* The start of the session that was asked for */
    DEFINE PRIVATE VARIABLE cAskedStart      AS CHARACTER NO-UNDO.
    /* What the activity is of */
    DEFINE PRIVATE VARIABLE cShown           AS CHARACTER NO-UNDO.
    DEFINE PRIVATE VARIABLE dtNextRefresh    AS DATETIME  NO-UNDO INITIAL ?.

    DEFINE PUBLIC EVENT Changed SIGNATURE VOID ().

    /* Of a reset that has to read new counters: reading, done until the next refresh, failed, or blank. If it fails, the tables
       count from the data of ResetFrom */
    DEFINE PUBLIC PROPERTY ResetReading AS CHARACTER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY ResetFrom    AS CHARACTER NO-UNDO GET. PRIVATE SET.

    DEFINE PUBLIC PROPERTY View  AS TableView  NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Marks AS TableMarks NO-UNDO GET. PRIVATE SET.

    /* Why the names of the indexes could not be loaded, or blank */
    DEFINE PUBLIC PROPERTY IndexError AS CHARACTER NO-UNDO GET. PRIVATE SET.

    /* The chosen database tells the reads of its indexes */
    DEFINE PUBLIC PROPERTY IndexSupported AS LOGICAL NO-UNDO
        GET():
            RETURN JsonReader:GetFlag(oSelection:GetDatabase(), "index_activity") EQ TRUE.
        END GET.
    /* The user wants them, and they can be had */
    DEFINE PUBLIC PROPERTY IndexActivity AS LOGICAL NO-UNDO
        GET():
            RETURN oPreferences:IndexActivity AND THIS-OBJECT:IndexSupported.
        END GET.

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
            oIndexes          = NEW IndexList()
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
            dtNextRefresh                   = ?
            THIS-OBJECT:SecondsUntilRefresh = ?.
    END METHOD.

    /* The app closes */
    METHOD PUBLIC VOID Close():
        CloseScreen().
        ASSIGN
            iStatsAttempt    = iStatsAttempt + 1
            lLoadingStats    = FALSE
            iBaselineAttempt = iBaselineAttempt + 1
            iIndexAttempt    = iIndexAttempt + 1
            lLoadingIndexes  = FALSE.
        THIS-OBJECT:ResetReading = "".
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
            lLoadingSessions = TRUE.
        Changed:Publish().
        Send(NEW Request("sessions", oSelection:DatabaseId, ?, iSessionsAttempt)).
    END METHOD.

    /* The user wants it now, so the next automatic one comes a whole interval later */
    METHOD PUBLIC VOID RefreshNow():
        ScheduleRefresh().
        Refresh().
    END METHOD.

    METHOD PUBLIC VOID ResetBaseline():
        oActivity:ResetBaseline().
        ASSIGN
            iBaselineAttempt         = iBaselineAttempt + 1
            THIS-OBJECT:ResetReading = "".
        /* Also while the indexes are not shown, so that they count from now if they are switched on later. Until the reading is
           there, and if it fails, the tables count from the last data */
        IF oActivity:NeedsIndexBaseline AND THIS-OBJECT:IndexSupported THEN DO:
            ASSIGN
                THIS-OBJECT:ResetReading = "reading"
                THIS-OBJECT:ResetFrom    = oActivity:LastUpdated.
            /* Reading a database directly answers at once */
            Send(NEW Request("baseline", oSelection:DatabaseId, oSelection:SessionId, iBaselineAttempt, TRUE)).
        END.
        UpdateView().
    END METHOD.

    METHOD PUBLIC VOID ChooseIndexActivity ( INPUT plShow AS LOGICAL ):
        oPreferences:SetIndexActivity(plShow).
        /* The names are loaded anew when they are switched on */
        ForgetIndexList().
        IF NOT plShow THEN oActivity:DropIndexes().
        UpdateView().
        IF plShow THEN Refresh().
    END METHOD.

    METHOD PUBLIC LOGICAL IsSectionOpen ( INPUT pcTable AS CHARACTER ):
        RETURN THIS-OBJECT:IndexActivity AND oIndexes:IsOpen(pcTable).
    END METHOD.

    METHOD PUBLIC VOID ToggleSection ( INPUT pcTable AS CHARACTER ):
        oIndexes:Toggle(pcTable).
        UpdateView().
    END METHOD.

    /* The indexes of a table as they are to be shown, by position. pcNote is blank, or why there are none: loading, failed,
       unknown (the table is newer than the list), none (it has no indexes) or idle (all are hidden). Those that are not
       counted are in piNotCounted, also if they are hidden */
    METHOD PUBLIC VOID GetSection
        ( INPUT  pcTable       AS CHARACTER,
          OUTPUT TABLE FOR ttIndex,
          OUTPUT pcNote        AS CHARACTER,
          OUTPUT piNotCounted  AS INTEGER ):

        DEFINE VARIABLE iPosition AS INTEGER NO-UNDO.
        DEFINE VARIABLE lAny      AS LOGICAL NO-UNDO.

        EMPTY TEMP-TABLE ttIndex.
        IF NOT oIndexes:Loaded THEN DO:
            pcNote = (IF THIS-OBJECT:IndexError EQ "" THEN "loading" ELSE "failed").
            RETURN.
        END.
        IF NOT oIndexes:GetIndexes(pcTable, OUTPUT TABLE ttIndex BY-REFERENCE) THEN DO:
            pcNote = "unknown".
            RETURN.
        END.
        oActivity:GetIndexReads(pcTable, oPreferences:ComparisonWindow, OUTPUT TABLE ttReads BY-REFERENCE).

        FOR EACH ttIndex:
            lAny = TRUE.
            FIND ttReads WHERE ttReads.index_name EQ ttIndex.index_name NO-ERROR.
            IF AVAILABLE ttReads THEN
                ASSIGN
                    ttIndex.reads   = ttReads.reads
                    ttIndex.counted = ttReads.counted.
            IF NOT ttIndex.counted THEN piNotCounted = piNotCounted + 1.
            /* Unknown is not the same as without reads, so those stay */
            IF oPreferences:HideInactive AND (NOT ttIndex.counted OR ttIndex.reads EQ 0) THEN DO:
                DELETE ttIndex.
                NEXT.
            END.
            ttIndex.sort_reads = (IF NOT ttIndex.counted THEN -2 ELSE IF ttIndex.reads EQ ? THEN -1 ELSE ttIndex.reads).
        END.

        FOR EACH ttIndex BY ttIndex.sort_reads DESCENDING BY ttIndex.index_name:
            ASSIGN
                iPosition        = iPosition + 1
                ttIndex.position = iPosition.
        END.
        IF iPosition EQ 0 THEN pcNote = (IF lAny THEN "idle" ELSE "none").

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
        THIS-OBJECT:View:Update(oActivity, THIS-OBJECT:Marks, oPreferences, THIS-OBJECT:IndexActivity).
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

        IF poReply:Asked:Kind EQ "indexes" THEN DO:
            IF poReply:Asked:Attempt EQ iIndexAttempt THEN HandleIndexes(poReply).
            RETURN.
        END.
        IF poReply:Asked:Kind EQ "baseline" THEN DO:
            IF poReply:Asked:Attempt EQ iBaselineAttempt THEN HandleBaseline(poReply).
            RETURN.
        END.

        IF poReply:Asked:Kind EQ "stats" THEN DO:
            IF poReply:Asked:Attempt EQ iStatsAttempt THEN HandleStats(poReply).
            RETURN.
        END.

        IF poReply:Asked:Attempt NE iSessionsAttempt THEN RETURN.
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
        LoadIndexList().
        Send(NEW Request("stats", oSelection:DatabaseId, oSelection:SessionId, iStatsAttempt, THIS-OBJECT:IndexActivity)).
    END METHOD.

    /* Only once for a database. A failed load is tried again with the next refresh */
    METHOD PRIVATE VOID LoadIndexList():
        IF NOT THIS-OBJECT:IndexActivity OR oIndexes:Loaded OR lLoadingIndexes THEN RETURN.
        ASSIGN
            iIndexAttempt          = iIndexAttempt + 1
            lLoadingIndexes        = TRUE.
        Send(NEW Request("indexes", oSelection:DatabaseId, ?, iIndexAttempt)).
    END METHOD.

    METHOD PRIVATE VOID ForgetIndexList():
        oIndexes:Clear().
        ASSIGN
            iIndexAttempt          = iIndexAttempt + 1
            lLoadingIndexes        = FALSE
            THIS-OBJECT:IndexError = "".
    END METHOD.

    METHOD PRIVATE VOID HandleIndexes ( INPUT poReply AS Reply ):
        lLoadingIndexes = FALSE.
        IF NOT poReply:Succeeded THEN
            THIS-OBJECT:IndexError = "Could not load the indexes. " + poReply:DescribeFailure().
        ELSE IF NOT TakeIndexList(poReply:Body) THEN
            THIS-OBJECT:IndexError = "Could not load the indexes. " + NEW Reply(poReply:Asked, "invalid", 0):DescribeFailure().
        ELSE
            THIS-OBJECT:IndexError = "".
        UpdateView().
    END METHOD.

    METHOD PRIVATE LOGICAL TakeIndexList ( INPUT poBody AS JsonObject ):
        oIndexes:SetList(poBody).
        RETURN TRUE.
        CATCH oError AS Progress.Lang.Error:
            RETURN FALSE.
        END CATCH.
    END METHOD.

    /* Without it, the tables count from the last data, and the indexes show nothing since the reset, until the next one */
    METHOD PRIVATE VOID HandleBaseline ( INPUT poReply AS Reply ):
        THIS-OBJECT:ResetReading = (IF TakeBaseline(poReply) THEN "done" ELSE "failed").
        UpdateView().
    END METHOD.

    /* False if the answer is no start to count from */
    METHOD PRIVATE LOGICAL TakeBaseline ( INPUT poReply AS Reply ):

        DEFINE VARIABLE cStart AS CHARACTER NO-UNDO.

        IF NOT poReply:Succeeded THEN RETURN FALSE.
        cStart = JsonReader:GetText(poReply:Body, "session_started_at").
        IF poReply:Asked:SessionId NE ? AND cStart NE ? AND oSelection:SessionStart NE ? AND cStart NE oSelection:SessionStart THEN
            RETURN FALSE.
        RETURN oActivity:SetBaseline(poReply:Body).

        CATCH oError AS Progress.Lang.Error:
            /* Damaged, which is the same as no answer */
            RETURN FALSE.
        END CATCH.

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

        IF NOT TakeCounters(poReply:Body, poReply:Asked:Indexes) THEN DO:
            Reject("Could not refresh table activity data. " + NEW Reply(poReply:Asked, "invalid", 0):DescribeFailure()).
            RETURN.
        END.
        THIS-OBJECT:Stale = FALSE.
        IF THIS-OBJECT:ResetReading EQ "done" THEN THIS-OBJECT:ResetReading = "".
        /* After a restart, everything counts from zero, and a reading that is still on its way is of no use */
        IF oActivity:RestartedAt NE "" AND NOT oActivity:NeedsIndexBaseline AND THIS-OBJECT:ResetReading NE "" THEN
            ASSIGN
                iBaselineAttempt         = iBaselineAttempt + 1
                THIS-OBJECT:ResetReading = "".
        UpdateView().

    END METHOD.

    /* Returns false if the answer is damaged. Apart from the rest, so that an error of a window does not look like one of the server */
    METHOD PRIVATE LOGICAL TakeCounters ( INPUT poBody AS JsonObject, INPUT plIndexes AS LOGICAL ):
        oActivity:SetCounters(poBody, plIndexes).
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
        /* Open tables stay open until another database, or a database of another server, is chosen */
        IF oServers:ActiveId NE ? AND oSelection:DatabaseId NE ? THEN DO:
            IF cOpenDatabase NE "" AND cOpenDatabase NE oServers:ActiveId + "/" + oSelection:DatabaseId THEN oIndexes:CloseAll().
            cOpenDatabase = oServers:ActiveId + "/" + oSelection:DatabaseId.
        END.
        /* The indexes are of a database, whatever the session */
        IF cIndexServer NE STRING(oServers:SelectionVersion) OR cIndexDatabase NE oSelection:DatabaseId THEN DO:
            ForgetIndexList().
            ASSIGN
                cIndexServer   = STRING(oServers:SelectionVersion)
                cIndexDatabase = oSelection:DatabaseId.
        END.
        iBaselineAttempt = iBaselineAttempt + 1.
        ASSIGN
            THIS-OBJECT:ResetReading = ""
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
