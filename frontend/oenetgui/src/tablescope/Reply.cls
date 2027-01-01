/* The answer to a request, or why there is none */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonDataType.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.
USING tablescope.Request.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Reply:

    DEFINE PUBLIC PROPERTY Asked      AS Request    NO-UNDO GET. PRIVATE SET.
    /* ok, timeout, unreachable, http, invalid or local */
    DEFINE PUBLIC PROPERTY Outcome    AS CHARACTER  NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY HttpStatus AS INTEGER    NO-UNDO GET. PRIVATE SET.
    /* Only there if the outcome is ok */
    DEFINE PUBLIC PROPERTY Body       AS JsonObject NO-UNDO GET. PRIVATE SET.

    DEFINE PUBLIC PROPERTY Succeeded AS LOGICAL NO-UNDO
        GET():
            RETURN THIS-OBJECT:Outcome EQ "ok".
        END GET.

    /* Without a complete list, an answer does not say what is gone, so it is invalid */
    CONSTRUCTOR PUBLIC Reply ( INPUT poAsked AS Request, INPUT poBody AS JsonObject ):
        THIS-OBJECT:Asked = poAsked.
        IF LOOKUP(poAsked:Kind, "databases,sessions") GT 0 AND NOT IsComplete(JsonReader:GetArray(poBody, poAsked:Kind)) THEN
            THIS-OBJECT:Outcome = "invalid".
        ELSE IF poAsked:Kind EQ "databases" AND NOT HasUsableUnavailable(poBody) THEN
            THIS-OBJECT:Outcome = "invalid".
        ELSE
            ASSIGN
                THIS-OBJECT:Outcome = "ok"
                THIS-OBJECT:Body    = poBody.
    END CONSTRUCTOR.

    CONSTRUCTOR PUBLIC Reply ( INPUT poAsked AS Request, INPUT pcOutcome AS CHARACTER, INPUT piHttpStatus AS INTEGER ):
        ASSIGN
            THIS-OBJECT:Asked      = poAsked
            THIS-OBJECT:Outcome    = pcOutcome
            THIS-OBJECT:HttpStatus = piHttpStatus.
    END CONSTRUCTOR.

    /* Whether every entry has the ID that the app needs */
    METHOD PRIVATE LOGICAL IsComplete ( INPUT poList AS JsonArray ):
        DEFINE VARIABLE oEntry AS JsonObject NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER    NO-UNDO.
        IF NOT VALID-OBJECT(poList) THEN RETURN FALSE.
        DO i = 1 TO poList:Length:
            oEntry = JsonReader:GetObject(poList, i).
            /* An unknown ID makes the condition unknown, and that counts as unusable too */
            IF (IF THIS-OBJECT:Asked:Kind EQ "databases" THEN JsonReader:GetText(oEntry, "db_id") GT ""
                ELSE JsonReader:GetCount(oEntry, "session_id") GT 0) EQ TRUE THEN NEXT.
            RETURN FALSE.
        END.
        RETURN TRUE.
    END METHOD.

    /* Servers leave it out if every database can be read, and older ones always do */
    METHOD PRIVATE LOGICAL HasUsableUnavailable ( INPUT poBody AS JsonObject ):
        DEFINE VARIABLE oList AS JsonArray NO-UNDO.
        DEFINE VARIABLE i     AS INTEGER   NO-UNDO.
        IF NOT poBody:Has("unavailable_db_ids") THEN RETURN TRUE.
        oList = JsonReader:GetArray(poBody, "unavailable_db_ids").
        IF NOT VALID-OBJECT(oList) THEN RETURN FALSE.
        DO i = 1 TO oList:Length:
            IF oList:GetType(i) NE JsonDataType:STRING OR oList:GetCharacter(i) EQ "" THEN RETURN FALSE.
        END.
        RETURN TRUE.
    END METHOD.

    /* Says what went wrong, because each cause needs something else to be done */
    METHOD PUBLIC CHARACTER DescribeFailure():
        CASE THIS-OBJECT:Outcome:
            WHEN "timeout" THEN
                RETURN "The server did not answer in time.".
            WHEN "unreachable" THEN
                RETURN "The server cannot be reached.".
            WHEN "local" THEN
                RETURN "The database cannot be read. It may have stopped.".
            WHEN "http" THEN
                RETURN (IF THIS-OBJECT:HttpStatus EQ 404
                        THEN "The server does not know this address or database (404)."
                        ELSE SUBSTITUTE("The server answered with an error (&1).", THIS-OBJECT:HttpStatus)).
            OTHERWISE
                RETURN "The server sent an answer that the app does not understand.".
        END CASE.
    END METHOD.

END CLASS.
