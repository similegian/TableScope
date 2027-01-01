/* What to ask a server for */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Request:

    /* health, databases, sessions, indexes, stats, or baseline: stats that only a reset of the index activity uses */
    DEFINE PUBLIC PROPERTY Kind       AS CHARACTER NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY DatabaseId AS CHARACTER NO-UNDO GET. PRIVATE SET.
    /* ? for all sessions */
    DEFINE PUBLIC PROPERTY SessionId  AS INT64     NO-UNDO GET. PRIVATE SET.
    /* Lets the one who asked ignore replies that are no longer of use */
    DEFINE PUBLIC PROPERTY Attempt    AS INTEGER   NO-UNDO GET. PRIVATE SET.
    /* Whether the stats have the reads of the indexes too */
    DEFINE PUBLIC PROPERTY Indexes    AS LOGICAL   NO-UNDO GET. PRIVATE SET.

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

    CONSTRUCTOR PUBLIC Request
        ( INPUT pcKind       AS CHARACTER,
          INPUT pcDatabaseId AS CHARACTER,
          INPUT piSessionId  AS INT64,
          INPUT piAttempt    AS INTEGER,
          INPUT plIndexes    AS LOGICAL ):
        THIS-OBJECT(pcKind, pcDatabaseId, piSessionId, piAttempt).
        THIS-OBJECT:Indexes = plIndexes.
    END CONSTRUCTOR.

END CLASS.
