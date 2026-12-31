/* What to ask a server for */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Request:

    /* health, databases, sessions or stats */
    DEFINE PUBLIC PROPERTY Kind       AS CHARACTER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY DatabaseId AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* ? for all sessions */
    DEFINE PUBLIC PROPERTY SessionId  AS INT64     NO-UNDO GET. PRIVATE SET.
    /* Lets the one who asked ignore replies that are no longer of use */
    DEFINE PUBLIC PROPERTY Attempt    AS INTEGER   NO-UNDO GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC Request
        ( INPUT pcKind       AS CHARACTER,
          INPUT pcDatabaseId AS CHARACTER,
          INPUT piSessionId  AS INT64,
          INPUT piAttempt    AS INTEGER ):
        ASSIGN
            THIS-OBJECT:Kind       = pcKind
            THIS-OBJECT:DatabaseId = pcDatabaseId
            THIS-OBJECT:SessionId  = piSessionId
            THIS-OBJECT:Attempt    = piAttempt.
    END CONSTRUCTOR.

END CLASS.
