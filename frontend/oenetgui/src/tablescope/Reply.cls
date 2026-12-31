/* The answer to a request, or why there is none */

USING Progress.Json.ObjectModel.JsonObject.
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

    CONSTRUCTOR PUBLIC Reply ( INPUT poAsked AS Request, INPUT poBody AS JsonObject ):
        ASSIGN
            THIS-OBJECT:Asked   = poAsked
            THIS-OBJECT:Outcome = "ok"
            THIS-OBJECT:Body    = poBody.
    END CONSTRUCTOR.

    CONSTRUCTOR PUBLIC Reply ( INPUT poAsked AS Request, INPUT pcOutcome AS CHARACTER, INPUT piHttpStatus AS INTEGER ):
        ASSIGN
            THIS-OBJECT:Asked      = poAsked
            THIS-OBJECT:Outcome    = pcOutcome
            THIS-OBJECT:HttpStatus = piHttpStatus.
    END CONSTRUCTOR.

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
