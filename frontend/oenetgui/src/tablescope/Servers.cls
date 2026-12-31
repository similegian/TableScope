/* The user's list of servers, and which one is used. The databases of this session are one more, with a fixed ID */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.
USING tablescope.Settings.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Servers:

    DEFINE PUBLIC STATIC PROPERTY LocalId   AS CHARACTER NO-UNDO INITIAL "local" GET. PRIVATE SET.
    DEFINE PUBLIC STATIC PROPERTY LocalName AS CHARACTER NO-UNDO INITIAL "This session's databases" GET. PRIVATE SET.

    DEFINE PRIVATE TEMP-TABLE ttServer NO-UNDO
        FIELD position    AS INTEGER
        FIELD id          AS CHARACTER
        FIELD server_name AS CHARACTER
        FIELD base_url    AS CHARACTER CASE-SENSITIVE
        FIELD description AS CHARACTER
        INDEX idx0 IS PRIMARY UNIQUE position
        INDEX idx1 IS UNIQUE id.

    DEFINE PRIVATE VARIABLE oSettings AS Settings NO-UNDO.

    /* ? if none is used */
    DEFINE PUBLIC PROPERTY ActiveId AS CHARACTER NO-UNDO INITIAL ? GET. PRIVATE SET.
    /* Goes up when the data on screen comes from somewhere else now */
    DEFINE PUBLIC PROPERTY SelectionVersion AS INTEGER NO-UNDO GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC Servers ( INPUT poSettings AS Settings ):
        DEFINE VARIABLE cId AS CHARACTER NO-UNDO.
        oSettings = poSettings.
        LoadList().
        cId = JsonReader:GetText(oSettings:GetValues(), "lastServerId").
        IF IsSaved(cId) THEN THIS-OBJECT:ActiveId = cId.
    END CONSTRUCTOR.

    /* Skips damaged entries, but they stay in the file */
    METHOD PRIVATE VOID LoadList():

        DEFINE VARIABLE oList  AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oEntry AS JsonObject NO-UNDO.
        DEFINE VARIABLE cId    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cUrl   AS CHARACTER  NO-UNDO CASE-SENSITIVE.
        DEFINE VARIABLE i      AS INTEGER    NO-UNDO.

        EMPTY TEMP-TABLE ttServer.
        oList = JsonReader:GetArray(oSettings:GetValues(), "servers").
        IF NOT VALID-OBJECT(oList) THEN RETURN.
        DO i = 1 TO oList:Length:
            ASSIGN
                oEntry = JsonReader:GetObject(oList, i)
                cId    = JsonReader:GetText(oEntry, "id")
                cUrl   = NormalizeUrl(JsonReader:GetText(oEntry, "baseUrl")).
            IF cId EQ ? OR JsonReader:GetText(oEntry, "name") EQ ? OR cUrl EQ ? OR HasQuery(cUrl)
                OR JsonReader:GetText(oEntry, "description") EQ ? OR CAN-FIND(ttServer WHERE ttServer.id EQ cId) THEN NEXT.
            CREATE ttServer.
            ASSIGN
                ttServer.position    = i
                ttServer.id          = cId
                ttServer.server_name = oEntry:GetCharacter("name")
                ttServer.base_url    = cUrl
                ttServer.description = oEntry:GetCharacter("description").
        END.

    END METHOD.

    /* Before a server is added or changed, because another copy of the app may have changed the list */
    METHOD PRIVATE VOID ReloadList():

        DEFINE VARIABLE cPreviousUrl AS CHARACTER CASE-SENSITIVE NO-UNDO.

        cPreviousUrl = GetBaseUrl(THIS-OBJECT:ActiveId).
        oSettings:ReloadFile().
        LoadList().
        IF THIS-OBJECT:ActiveId EQ ? THEN RETURN.
        IF NOT IsSaved(THIS-OBJECT:ActiveId) THEN
            /* Not saved, because the file has what the other copy uses now */
            ASSIGN
                THIS-OBJECT:ActiveId         = ?
                THIS-OBJECT:SelectionVersion = THIS-OBJECT:SelectionVersion + 1.
        ELSE IF GetBaseUrl(THIS-OBJECT:ActiveId) NE cPreviousUrl THEN
            THIS-OBJECT:SelectionVersion = THIS-OBJECT:SelectionVersion + 1.

    END METHOD.

    /* The saved ones, without the databases of this session */
    METHOD PUBLIC JsonArray GetList():
        DEFINE VARIABLE oList AS JsonArray NO-UNDO.
        oList = NEW JsonArray().
        FOR EACH ttServer BY ttServer.position:
            oList:Add(BuildEntry(BUFFER ttServer)).
        END.
        RETURN oList.
    END METHOD.

    METHOD PRIVATE JsonObject BuildEntry ( BUFFER pbServer FOR ttServer ):
        DEFINE VARIABLE oEntry AS JsonObject NO-UNDO.
        oEntry = NEW JsonObject().
        oEntry:Add("id",          pbServer.id).
        oEntry:Add("name",        pbServer.server_name).
        oEntry:Add("baseUrl",     pbServer.base_url).
        oEntry:Add("description", pbServer.description).
        RETURN oEntry.
    END METHOD.

    METHOD PUBLIC LOGICAL IsSaved ( INPUT pcId AS CHARACTER ):
        RETURN pcId NE ? AND (pcId EQ LocalId OR CAN-FIND(ttServer WHERE ttServer.id EQ pcId)).
    END METHOD.

    METHOD PUBLIC CHARACTER GetName ( INPUT pcId AS CHARACTER ):
        IF pcId EQ LocalId THEN RETURN LocalName.
        FIND ttServer WHERE ttServer.id EQ pcId NO-ERROR.
        RETURN (IF AVAILABLE ttServer THEN ttServer.server_name ELSE ?).
    END METHOD.

    METHOD PUBLIC CHARACTER GetBaseUrl ( INPUT pcId AS CHARACTER ):
        FIND ttServer WHERE ttServer.id EQ pcId NO-ERROR.
        RETURN (IF AVAILABLE ttServer THEN ttServer.base_url ELSE ?).
    END METHOD.

    METHOD PUBLIC CHARACTER GetDescription ( INPUT pcId AS CHARACTER ):
        FIND ttServer WHERE ttServer.id EQ pcId NO-ERROR.
        RETURN (IF AVAILABLE ttServer THEN ttServer.description ELSE ?).
    END METHOD.

    /* Returns why the server was not added, or blank if it was */
    METHOD PUBLIC CHARACTER AddServer
        ( INPUT pcName        AS CHARACTER,
          INPUT pcBaseUrl     AS CHARACTER,
          INPUT pcDescription AS CHARACTER ):
        ReloadList().
        RETURN SaveServer(GUID, pcName, pcBaseUrl, pcDescription).
    END METHOD.

    /* Returns why the server was not changed, or blank if it was */
    METHOD PUBLIC CHARACTER ChangeServer
        ( INPUT pcId          AS CHARACTER,
          INPUT pcName        AS CHARACTER,
          INPUT pcBaseUrl     AS CHARACTER,
          INPUT pcDescription AS CHARACTER ):

        DEFINE VARIABLE cPreviousUrl AS CHARACTER CASE-SENSITIVE NO-UNDO.
        DEFINE VARIABLE cProblem     AS CHARACTER NO-UNDO.

        ReloadList().
        cPreviousUrl = GetBaseUrl(pcId).
        IF cPreviousUrl EQ ? THEN
            RETURN "This server is no longer saved.".

        cProblem = SaveServer(pcId, pcName, pcBaseUrl, pcDescription).
        /* The data on screen came from the old address */
        IF pcId EQ THIS-OBJECT:ActiveId AND GetBaseUrl(pcId) NE cPreviousUrl THEN
            THIS-OBJECT:SelectionVersion = THIS-OBJECT:SelectionVersion + 1.
        RETURN cProblem.

    END METHOD.

    METHOD PUBLIC VOID RemoveServer ( INPUT pcId AS CHARACTER ):
        FIND ttServer WHERE ttServer.id EQ pcId NO-ERROR.
        IF NOT AVAILABLE ttServer THEN RETURN.
        DELETE ttServer.
        oSettings:SetEntry("servers", pcId, ?).
        IF pcId NE THIS-OBJECT:ActiveId THEN RETURN.
        ASSIGN
            THIS-OBJECT:ActiveId         = ?
            THIS-OBJECT:SelectionVersion = THIS-OBJECT:SelectionVersion + 1.
        /* Another copy of the app may use another server now */
        IF JsonReader:GetText(oSettings:GetValues(), "lastServerId") EQ pcId THEN
            oSettings:SetSelection(?, ?, ?).
    END METHOD.

    /* Returns false if the server is no longer saved */
    METHOD PUBLIC LOGICAL SelectServer ( INPUT pcId AS CHARACTER ):
        IF NOT IsSaved(pcId) THEN RETURN FALSE.
        SetActive(pcId).
        RETURN TRUE.
    END METHOD.

    METHOD PRIVATE VOID SetActive ( INPUT pcId AS CHARACTER ):
        IF pcId EQ THIS-OBJECT:ActiveId THEN RETURN.
        ASSIGN
            THIS-OBJECT:ActiveId         = pcId
            THIS-OBJECT:SelectionVersion = THIS-OBJECT:SelectionVersion + 1.
        /* The last database and session belong to the previous server */
        oSettings:SetSelection(pcId, ?, ?).
    END METHOD.

    METHOD PRIVATE CHARACTER SaveServer
        ( INPUT pcId          AS CHARACTER,
          INPUT pcName        AS CHARACTER,
          INPUT pcBaseUrl     AS CHARACTER,
          INPUT pcDescription AS CHARACTER ):

        DEFINE VARIABLE cName     AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cUrl      AS CHARACTER NO-UNDO CASE-SENSITIVE.
        DEFINE VARIABLE iPosition AS INTEGER   NO-UNDO.

        cName = TRIM(pcName).
        IF cName EQ "" THEN
            RETURN "Server name cannot be empty".
        cUrl = NormalizeUrl(pcBaseUrl).
        IF cUrl EQ ? THEN
            RETURN "The base URL must be a valid HTTP or HTTPS address".
        /* The address of each request is added to the end */
        IF HasQuery(cUrl) THEN
            RETURN 'The base URL must end before any "?" or "#"'.
        IF cName EQ LocalName OR CAN-FIND(FIRST ttServer WHERE ttServer.server_name EQ cName AND ttServer.id NE pcId) THEN
            RETURN SUBSTITUTE('A server with name "&1" already exists', cName).
        IF CAN-FIND(FIRST ttServer WHERE ttServer.base_url EQ cUrl AND ttServer.id NE pcId) THEN
            RETURN SUBSTITUTE('A server with URL "&1" already exists', cUrl).

        FIND ttServer WHERE ttServer.id EQ pcId NO-ERROR.
        IF NOT AVAILABLE ttServer THEN DO:
            FIND LAST ttServer NO-ERROR.
            iPosition = (IF AVAILABLE ttServer THEN ttServer.position + 1 ELSE 1).
            CREATE ttServer.
            ASSIGN
                ttServer.position = iPosition
                ttServer.id       = pcId.
        END.
        ASSIGN
            ttServer.server_name = cName
            ttServer.base_url    = cUrl
            ttServer.description = pcDescription.
        oSettings:SetEntry("servers", pcId, BuildEntry(BUFFER ttServer)).
        RETURN "".

    END METHOD.

    METHOD PRIVATE LOGICAL HasQuery ( INPUT pcUrl AS CHARACTER ):
        RETURN INDEX(pcUrl, "?") GT 0 OR INDEX(pcUrl, "#") GT 0.
    END METHOD.

    /* Returns the address without a slash at the end, or ? if it is not an HTTP or HTTPS one. A user name in it is dropped.
       Keeps a query or fragment, so that it can be refused with a reason */
    METHOD PRIVATE CHARACTER NormalizeUrl ( INPUT pcUrl AS CHARACTER ):

        DEFINE VARIABLE oUri AS System.Uri NO-UNDO.

        IF pcUrl EQ ? THEN RETURN ?.
        oUri = NEW System.Uri(TRIM(pcUrl)).
        IF LOOKUP(oUri:Scheme, "http,https") EQ 0 OR oUri:Host EQ "" THEN
            RETURN ?.
        RETURN oUri:Scheme + "://" + oUri:Authority + RIGHT-TRIM(oUri:AbsolutePath, "/") + oUri:Query + oUri:Fragment.

        CATCH oError AS Progress.Lang.Error:
            RETURN ?.
        END CATCH.

    END METHOD.

END CLASS.
