/* Takes the user from a server to a database and its monitor, and back to the last ones after a start */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Connector IMPLEMENTS IReplyHandler:

    DEFINE PRIVATE VARIABLE oServers   AS Servers       NO-UNDO.
    DEFINE PRIVATE VARIABLE oSelection AS Selection     NO-UNDO.
    DEFINE PRIVATE VARIABLE oFinder    AS ISourceFinder NO-UNDO.

    /* Goes up with every step the user takes, so that replies to earlier ones can be ignored */
    DEFINE PRIVATE VARIABLE iAttempt   AS INTEGER   NO-UNDO.
    /* While returning to the last selection. If that fails, it is kept, so that connecting again can return to it */
    DEFINE PRIVATE VARIABLE lRestoring     AS LOGICAL   NO-UNDO.
    /* The server that is being tried. It is not selected until it answers */
    DEFINE PRIVATE VARIABLE cTrying        AS CHARACTER NO-UNDO INITIAL ?.

    DEFINE PUBLIC EVENT Changed SIGNATURE VOID ().

    /* servers, databases or monitor */
    DEFINE PUBLIC PROPERTY Screen         AS CHARACTER NO-UNDO INITIAL "servers" GET. PRIVATE SET.
    /* The name of the server that has not answered yet, or blank */
    DEFINE PUBLIC PROPERTY ConnectingTo   AS CHARACTER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY ErrorMessage   AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* The error is that the list of databases could not be loaded, so the user can try again */
    DEFINE PUBLIC PROPERTY ListFailed     AS LOGICAL   NO-UNDO GET. PRIVATE SET.
    /* Why the chosen database, or any at all, cannot be opened now. Blank if there is no such problem */
    DEFINE PUBLIC PROPERTY UnavailableMessage AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* The last selection is still there, but its server did not answer */
    DEFINE PUBLIC PROPERTY RestoreFailed  AS LOGICAL   NO-UNDO GET. PRIVATE SET.
    /* Set if the server uses an unknown version of the API. The user decides */
    DEFINE PUBLIC PROPERTY VersionWarning AS CHARACTER NO-UNDO GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC Connector ( INPUT poServers AS Servers, INPUT poSelection AS Selection, INPUT poFinder AS ISourceFinder ):
        ASSIGN
            oServers   = poServers
            oSelection = poSelection
            oFinder    = poFinder.
    END CONSTRUCTOR.

    /* Returns to the last selection. plHasDatabases tells whether this session is connected to databases. They are used if the
       user has not used a server yet */
    METHOD PUBLIC VOID Start ( INPUT plHasDatabases AS LOGICAL ):
        IF oServers:ActiveId EQ ? AND plHasDatabases THEN
            oServers:SelectServer(Servers:LocalId).
        IF oServers:ActiveId EQ ? THEN
            ShowServers().
        ELSE
            Restore().
    END METHOD.

    METHOD PUBLIC VOID Close():
        NextStep().
    END METHOD.

    /* Stops waiting for a server */
    METHOD PUBLIC VOID ShowServers():
        NextStep().
        SetScreen("servers").
    END METHOD.

    METHOD PUBLIC VOID ClearError():
        THIS-OBJECT:ErrorMessage = "".
        Changed:Publish().
    END METHOD.

    METHOD PUBLIC VOID ConnectServer ( INPUT pcServerId AS CHARACTER ):
        IF NOT oServers:IsSaved(pcServerId) THEN DO:
            Fail("This server is no longer saved.").
            RETURN.
        END.
        NextStep().
        ASSIGN
            cTrying                  = pcServerId
            THIS-OBJECT:ConnectingTo = oServers:GetName(pcServerId).
        Changed:Publish().
        Send(pcServerId, "health", ?).
    END METHOD.

    /* The user wants to use a server with an unknown version */
    METHOD PUBLIC VOID ConnectAnyway():
        IF THIS-OBJECT:VersionWarning NE "" THEN UseServer(cTrying).
    END METHOD.

    /* The user does not want to use a server with an unknown version */
    METHOD PUBLIC VOID DismissVersionWarning():
        NextStep().
        Changed:Publish().
    END METHOD.

    /* The current database stays chosen, so that the user can go back to it */
    METHOD PUBLIC VOID ShowDatabases():
        IF oServers:ActiveId EQ ? THEN DO:
            ShowServers().
            RETURN.
        END.
        NextStep().
        THIS-OBJECT:ConnectingTo = oServers:GetName(oServers:ActiveId).
        SetScreen("databases").
        Send(oServers:ActiveId, "databases", ?).
    END METHOD.

    /* Or to what is missing for it */
    METHOD PUBLIC VOID ShowMonitor():
        IF VALID-OBJECT(oSelection:GetDatabase()) THEN
            ChooseDatabase(oSelection:DatabaseId).
        ELSE
            ShowDatabases().
    END METHOD.

    METHOD PUBLIC VOID ChooseDatabase ( INPUT pcDatabaseId AS CHARACTER ):

        DEFINE VARIABLE lCurrent AS LOGICAL NO-UNDO.

        lCurrent = pcDatabaseId EQ oSelection:DatabaseId.
        IF NOT oSelection:SelectDatabase(pcDatabaseId) THEN RETURN.
        IF NOT lCurrent THEN oSelection:SetSessions(?).
        NextStep().

        /* The current database keeps its session and baselines. A saved session that is not in the list, as after a failed start,
           has to be checked first */
        IF lCurrent AND (oSelection:SessionId EQ ? OR VALID-OBJECT(oSelection:GetSession())) THEN
            SetScreen("monitor").
        ELSE
            Send(oServers:ActiveId, "sessions", pcDatabaseId).

    END METHOD.

    /* This session is no longer connected to the database */
    METHOD PUBLIC VOID ForgetLocalDatabase ( INPUT pcDatabaseId AS CHARACTER ):

        DEFINE VARIABLE oRest AS JsonArray NO-UNDO.
        DEFINE VARIABLE i     AS INTEGER   NO-UNDO.

        IF oServers:ActiveId NE Servers:LocalId THEN RETURN.
        oRest = NEW JsonArray().
        DO i = 1 TO oSelection:Databases:Length:
            IF oSelection:Databases:GetJsonObject(i):GetCharacter("db_id") NE pcDatabaseId THEN
                oRest:Add(CAST(oSelection:Databases:GetJsonObject(i):Clone(), JsonObject)).
        END.
        oSelection:SetDatabases(oRest, oSelection:UnavailableIds).
        IF oSelection:DatabaseId EQ ? THEN oSelection:SetSessions(?).
        Changed:Publish().

    END METHOD.

    METHOD PUBLIC VOID HandleReply ( INPUT poReply AS Reply ):

        IF poReply:Asked:Attempt NE iAttempt THEN RETURN.

        IF poReply:Asked:Kind EQ "sessions" THEN DO:
            /* The monitor works without them. It keeps the chosen session, and checks it before it shows its activity */
            IF poReply:Succeeded THEN
                oSelection:SetSessions(JsonReader:GetArray(poReply:Body, "sessions")).
            THIS-OBJECT:ConnectingTo = "".
            SetScreen("monitor").
        END.
        ELSE IF NOT poReply:Succeeded THEN DO:
            THIS-OBJECT:ListFailed = poReply:Asked:Kind EQ "databases".
            Fail((IF lRestoring THEN SUBSTITUTE('Could not connect to "&1".', THIS-OBJECT:ConnectingTo)
                  ELSE IF poReply:Asked:Kind EQ "health" THEN "Could not connect to the selected server."
                  ELSE "Failed to load databases from the server.") + " " + poReply:DescribeFailure()).
        END.
        ELSE IF poReply:Asked:Kind EQ "health" THEN
            HandleVersion(JsonReader:GetText(poReply:Body, "version")).
        ELSE
            HandleDatabases(JsonReader:GetArray(poReply:Body, "databases"), JsonReader:GetArray(poReply:Body, "unavailable_db_ids")).

    END METHOD.

    METHOD PRIVATE VOID HandleVersion ( INPUT pcVersion AS CHARACTER ):

        IF pcVersion EQ ? THEN pcVersion = "unknown".

        IF lRestoring THEN DO:
            IF pcVersion EQ "1" THEN
                Send(oServers:ActiveId, "databases", ?).
            ELSE
                Fail(SUBSTITUTE('"&1" uses API version &2, which may be incompatible with this client.',
                    THIS-OBJECT:ConnectingTo, pcVersion)).
        END.
        ELSE IF pcVersion EQ "1" THEN
            UseServer(cTrying).
        ELSE DO:
            ASSIGN
                THIS-OBJECT:ConnectingTo   = ""
                THIS-OBJECT:VersionWarning = SUBSTITUTE("Server API version &1 may be incompatible with this client.", pcVersion).
            Changed:Publish().
        END.

    END METHOD.

    METHOD PRIVATE VOID UseServer ( INPUT pcServerId AS CHARACTER ):

        DEFINE VARIABLE lReturn AS LOGICAL NO-UNDO.

        lReturn = (THIS-OBJECT:RestoreFailed OR oSelection:DatabaseUnavailable)
            AND pcServerId EQ oServers:ActiveId AND THIS-OBJECT:VersionWarning EQ "".
        IF NOT oServers:SelectServer(pcServerId) THEN DO:
            Fail("This server is no longer saved.").
            RETURN.
        END.
        /* After a failed start, or while it cannot be read, the last database is still saved, so return to it */
        IF lReturn THEN DO:
            Restore().
            RETURN.
        END.
        /* These belong to the server that was used before */
        THIS-OBJECT:RestoreFailed = FALSE.
        oSelection:SetDatabases(?).
        oSelection:SetSessions(?).
        ShowDatabases().

    END METHOD.

    /* poUnavailableIds is ? if the server did not send it */
    METHOD PRIVATE VOID HandleDatabases ( INPUT poDatabases AS JsonArray, INPUT poUnavailableIds AS JsonArray ):

        DEFINE VARIABLE cOnly    AS CHARACTER NO-UNDO INITIAL ?.
        DEFINE VARIABLE lWaiting AS LOGICAL   NO-UNDO.

        lWaiting = oSelection:DatabaseUnavailable.
        oSelection:SetDatabases(poDatabases, poUnavailableIds).
        IF oSelection:DatabaseId EQ ? THEN oSelection:SetSessions(?).

        IF oSelection:DatabaseUnavailable OR (oSelection:Databases:Length EQ 0 AND oSelection:UnavailableIds:Length GT 0) THEN DO:
            ASSIGN
                lRestoring                     = FALSE
                THIS-OBJECT:RestoreFailed      = FALSE
                THIS-OBJECT:ConnectingTo       = ""
                THIS-OBJECT:UnavailableMessage = (
                    IF oSelection:DatabaseUnavailable
                    THEN SUBSTITUTE('The database "&1" cannot be read now.', oSelection:DatabaseId)
                    ELSE SUBSTITUTE('None of the databases of "&1" can be read now.', oServers:GetName(oServers:ActiveId)))
                    + (IF oSelection:Databases:Length EQ 0 THEN " Try again in a moment." ELSE " Try again, or choose another one.").
            SetScreen("databases").
            RETURN.
        END.

        IF oSelection:Databases:Length EQ 0 THEN DO:
            Fail(IF oServers:ActiveId EQ Servers:LocalId THEN "This session is not connected to a database."
                 ELSE SUBSTITUTE('No databases are configured for "&1".', oServers:GetName(oServers:ActiveId))).
            RETURN.
        END.

        IF oSelection:Databases:Length EQ 1 THEN
            cOnly = oSelection:Databases:GetJsonObject(1):GetCharacter("db_id").

        IF lRestoring AND oSelection:DatabaseId NE ? THEN
            /* Also checks that the saved session is still there */
            Send(oServers:ActiveId, "sessions", oSelection:DatabaseId).
        ELSE IF lWaiting AND oSelection:DatabaseId NE ? THEN
            /* The user was waiting for it */
            ChooseDatabase(oSelection:DatabaseId).
        ELSE IF cOnly NE ? THEN
            ChooseDatabase(cOnly).
        ELSE DO:
            ASSIGN
                lRestoring               = FALSE
                THIS-OBJECT:ConnectingTo = "".
            SetScreen("databases").
        END.

    END METHOD.

    METHOD PRIVATE VOID Restore():
        NextStep().
        ASSIGN
            lRestoring               = TRUE
            THIS-OBJECT:ConnectingTo = oServers:GetName(oServers:ActiveId).
        Changed:Publish().
        Send(oServers:ActiveId, "health", ?).
    END METHOD.

    METHOD PRIVATE VOID NextStep():
        ASSIGN
            iAttempt                       = iAttempt + 1
            lRestoring                     = FALSE
            THIS-OBJECT:ConnectingTo       = ""
            THIS-OBJECT:ErrorMessage       = ""
            THIS-OBJECT:ListFailed         = FALSE
            THIS-OBJECT:UnavailableMessage = ""
            THIS-OBJECT:VersionWarning     = "".
    END METHOD.

    METHOD PRIVATE VOID Fail ( INPUT pcMessage AS CHARACTER ):
        ASSIGN
            THIS-OBJECT:RestoreFailed = THIS-OBJECT:RestoreFailed OR lRestoring
            lRestoring                = FALSE
            THIS-OBJECT:ConnectingTo  = ""
            THIS-OBJECT:ErrorMessage  = pcMessage.
        SetScreen(IF THIS-OBJECT:RestoreFailed THEN "servers" ELSE THIS-OBJECT:Screen).
    END METHOD.

    METHOD PRIVATE VOID SetScreen ( INPUT pcScreen AS CHARACTER ):
        IF pcScreen EQ "monitor" THEN
            ASSIGN
                lRestoring                = FALSE
                THIS-OBJECT:RestoreFailed = FALSE.
        THIS-OBJECT:Screen = pcScreen.
        Changed:Publish().
    END METHOD.

    METHOD PRIVATE VOID Send ( INPUT pcServerId AS CHARACTER, INPUT pcKind AS CHARACTER, INPUT pcDatabaseId AS CHARACTER ):
        oFinder:FindSource(pcServerId):Send(NEW Request(pcKind, pcDatabaseId, ?, iAttempt), THIS-OBJECT).
    END METHOD.

END CLASS.
