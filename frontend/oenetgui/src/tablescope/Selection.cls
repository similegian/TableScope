/* The databases and sessions of the server that is used, and which of them are chosen */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Selection:

    DEFINE PRIVATE VARIABLE oSettings AS Settings NO-UNDO.
    DEFINE PRIVATE VARIABLE oServers  AS Servers  NO-UNDO.
    DEFINE PRIVATE VARIABLE iVersion  AS INTEGER  NO-UNDO.

    /* As in the API contract */
    DEFINE PUBLIC PROPERTY Databases AS JsonArray NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Sessions  AS JsonArray NO-UNDO GET. PRIVATE SET.
    /* The IDs of the databases that the server knows but cannot read now */
    DEFINE PUBLIC PROPERTY UnavailableIds AS JsonArray NO-UNDO GET. PRIVATE SET.

    /* ? if none is chosen. After a start this may be one that is not in the list yet */
    DEFINE PUBLIC PROPERTY DatabaseId AS CHARACTER NO-UNDO INITIAL ? GET. PRIVATE SET.
    /* ? for all sessions */
    DEFINE PUBLIC PROPERTY SessionId AS INT64 NO-UNDO INITIAL ? GET. PRIVATE SET.
    /* Databases give the number of an ended session to a new one, so the start tells them apart. ? if it is unknown */
    DEFINE PUBLIC PROPERTY SessionStart AS CHARACTER NO-UNDO INITIAL ? GET. PRIVATE SET.

    /* The server still knows the chosen database, but cannot read it now */
    DEFINE PUBLIC PROPERTY DatabaseUnavailable AS LOGICAL NO-UNDO
        GET():
            DEFINE VARIABLE i AS INTEGER NO-UNDO.
            IF THIS-OBJECT:DatabaseId EQ ? OR VALID-OBJECT(GetDatabase()) THEN RETURN FALSE.
            DO i = 1 TO THIS-OBJECT:UnavailableIds:Length:
                IF THIS-OBJECT:UnavailableIds:GetCharacter(i) EQ THIS-OBJECT:DatabaseId THEN RETURN TRUE.
            END.
            RETURN FALSE.
        END GET.

    /* Changes whenever the data on screen is of something else now */
    DEFINE PUBLIC PROPERTY Version AS CHARACTER NO-UNDO
        GET():
            RETURN SUBSTITUTE("&1/&2", oServers:SelectionVersion, iVersion).
        END GET.

    CONSTRUCTOR PUBLIC Selection ( INPUT poSettings AS Settings, INPUT poServers AS Servers ):

        DEFINE VARIABLE oSaved AS JsonObject NO-UNDO.

        ASSIGN
            oSettings                  = poSettings
            oServers                   = poServers
            THIS-OBJECT:Databases      = NEW JsonArray()
            THIS-OBJECT:Sessions       = NEW JsonArray()
            THIS-OBJECT:UnavailableIds = NEW JsonArray()
            THIS-OBJECT:DatabaseId     = JsonReader:GetText(oSettings:GetValues(), "lastDatabase")
            oSaved                     = JsonReader:GetObject(oSettings:GetValues(), "lastSession").
        THIS-OBJECT:SessionId = JsonReader:GetCount(oSaved, "session_id").
        IF THIS-OBJECT:SessionId NE ? THEN
            THIS-OBJECT:SessionStart = JsonReader:GetText(oSaved, "started_at").

    END CONSTRUCTOR.

    /* The chosen database, or ? if it is not in the list */
    METHOD PUBLIC JsonObject GetDatabase():
        RETURN FindDatabase(THIS-OBJECT:DatabaseId).
    END METHOD.

    /* The chosen session, or ? if it is not in the list */
    METHOD PUBLIC JsonObject GetSession():

        DEFINE VARIABLE oSession AS JsonObject NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER    NO-UNDO.

        IF THIS-OBJECT:SessionId NE ? THEN
            DO i = 1 TO THIS-OBJECT:Sessions:Length:
                oSession = THIS-OBJECT:Sessions:GetJsonObject(i).
                IF IsChosen(oSession) THEN RETURN oSession.
            END.
        RETURN ?.

    END METHOD.

    METHOD PUBLIC VOID SetDatabases ( INPUT poList AS JsonArray ):
        SetDatabases(poList, ?).
    END METHOD.

    /* Forgets the chosen database if it is not in the list, unless it is only unavailable. Both may be ? */
    METHOD PUBLIC VOID SetDatabases ( INPUT poList AS JsonArray, INPUT poUnavailableIds AS JsonArray ):

        DEFINE VARIABLE oDatabase AS JsonObject NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER    NO-UNDO.

        ASSIGN
            THIS-OBJECT:Databases      = NEW JsonArray()
            THIS-OBJECT:UnavailableIds = (IF VALID-OBJECT(poUnavailableIds) THEN poUnavailableIds ELSE NEW JsonArray()).
        IF VALID-OBJECT(poList) THEN
            DO i = 1 TO poList:Length:
                oDatabase = JsonReader:GetObject(poList, i).
                IF JsonReader:GetText(oDatabase, "db_id") NE ? THEN
                    THIS-OBJECT:Databases:Add(CAST(oDatabase:Clone(), JsonObject)).
            END.
        IF NOT VALID-OBJECT(GetDatabase()) AND NOT THIS-OBJECT:DatabaseUnavailable THEN
            SetDatabase(?).

    END METHOD.

    /* Returns false if the database is not in the list */
    METHOD PUBLIC LOGICAL SelectDatabase ( INPUT pcDatabaseId AS CHARACTER ):
        IF NOT VALID-OBJECT(FindDatabase(pcDatabaseId)) THEN RETURN FALSE.
        SetDatabase(pcDatabaseId).
        RETURN TRUE.
    END METHOD.

    /* Skips entries without a usable number. Returns to all sessions if the chosen one is not in the list, also when a
       new session has its number. poList may be ? */
    METHOD PUBLIC VOID SetSessions ( INPUT poList AS JsonArray ):

        DEFINE VARIABLE oSession AS JsonObject NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER    NO-UNDO.

        THIS-OBJECT:Sessions = NEW JsonArray().
        IF VALID-OBJECT(poList) THEN
            DO i = 1 TO poList:Length:
                oSession = JsonReader:GetObject(poList, i).
                IF JsonReader:GetCount(oSession, "session_id") NE ? THEN
                    THIS-OBJECT:Sessions:Add(CAST(oSession:Clone(), JsonObject)).
            END.
        SetSession(GetSession()).

    END METHOD.

    /* ? for all sessions. Ignores a session that is not in the list */
    METHOD PUBLIC VOID SelectSession ( INPUT piSessionId AS INT64 ):

        DEFINE VARIABLE oSession AS JsonObject NO-UNDO.
        DEFINE VARIABLE i        AS INTEGER    NO-UNDO.

        IF piSessionId EQ ? THEN
            SetSession(?).
        ELSE
            DO i = 1 TO THIS-OBJECT:Sessions:Length:
                oSession = THIS-OBJECT:Sessions:GetJsonObject(i).
                IF JsonReader:GetCount(oSession, "session_id") EQ piSessionId THEN DO:
                    SetSession(oSession).
                    RETURN.
                END.
            END.

    END METHOD.

    METHOD PRIVATE JsonObject FindDatabase ( INPUT pcDatabaseId AS CHARACTER ):

        DEFINE VARIABLE i AS INTEGER NO-UNDO.

        IF pcDatabaseId NE ? THEN
            DO i = 1 TO THIS-OBJECT:Databases:Length:
                IF THIS-OBJECT:Databases:GetJsonObject(i):GetCharacter("db_id") EQ pcDatabaseId THEN
                    RETURN THIS-OBJECT:Databases:GetJsonObject(i).
            END.
        RETURN ?.

    END METHOD.

    METHOD PRIVATE VOID SetDatabase ( INPUT pcDatabaseId AS CHARACTER ):
        IF pcDatabaseId EQ THIS-OBJECT:DatabaseId THEN RETURN.
        ASSIGN
            THIS-OBJECT:DatabaseId = pcDatabaseId
            iVersion               = iVersion + 1.
        SaveSelection().
    END METHOD.

    METHOD PRIVATE LOGICAL IsChosen ( INPUT poSession AS JsonObject ):
        DEFINE VARIABLE cStart AS CHARACTER NO-UNDO.
        cStart = JsonReader:GetText(poSession, "started_at").
        RETURN JsonReader:GetCount(poSession, "session_id") EQ THIS-OBJECT:SessionId
            AND (cStart EQ ? OR THIS-OBJECT:SessionStart EQ ? OR cStart EQ THIS-OBJECT:SessionStart).
    END METHOD.

    METHOD PRIVATE VOID SetSession ( INPUT poSession AS JsonObject ):

        DEFINE VARIABLE cStart AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE lSame  AS LOGICAL    NO-UNDO.

        IF NOT VALID-OBJECT(poSession) THEN DO:
            IF THIS-OBJECT:SessionId EQ ? THEN RETURN.
            ASSIGN
                THIS-OBJECT:SessionId    = ?
                THIS-OBJECT:SessionStart = ?
                iVersion                 = iVersion + 1.
            SaveSelection().
            RETURN.
        END.

        ASSIGN
            lSame  = THIS-OBJECT:SessionId NE ? AND IsChosen(poSession)
            cStart = JsonReader:GetText(poSession, "started_at").
        /* The start of the same session may only be known now */
        IF lSame AND (cStart EQ ? OR THIS-OBJECT:SessionStart NE ?) THEN RETURN.

        ASSIGN
            THIS-OBJECT:SessionId    = JsonReader:GetCount(poSession, "session_id")
            THIS-OBJECT:SessionStart = cStart.
        IF NOT lSame THEN iVersion = iVersion + 1.

        SaveSelection().

    END METHOD.

    /* Without a server there is nothing to return to, and the file may have what another copy of the app uses */
    METHOD PRIVATE VOID SaveSelection():
        DEFINE VARIABLE oSession AS JsonObject NO-UNDO.
        IF oServers:ActiveId EQ ? THEN RETURN.
        IF THIS-OBJECT:SessionId NE ? THEN DO:
            oSession = NEW JsonObject().
            oSession:Add("session_id", THIS-OBJECT:SessionId).
            IF THIS-OBJECT:SessionStart NE ? THEN oSession:Add("started_at", THIS-OBJECT:SessionStart).
        END.
        oSettings:SetSelection(oServers:ActiveId, THIS-OBJECT:DatabaseId, oSession).
    END METHOD.

END CLASS.
