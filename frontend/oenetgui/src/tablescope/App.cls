/* Everything behind the windows */

USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.App:

    DEFINE PUBLIC PROPERTY Settings    AS Settings         NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Servers     AS Servers          NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Selection   AS Selection        NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Preferences AS Preferences      NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Marks       AS TableMarks       NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Connections AS LocalConnections NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Connector   AS Connector        NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Monitor     AS Monitor          NO-UNDO GET. PRIVATE SET.

    /* The build writes it. Blank when the app runs from its source */
    DEFINE PUBLIC PROPERTY Version AS CHARACTER NO-UNDO
        GET():
            DEFINE VARIABLE cFile    AS CHARACTER NO-UNDO.
            DEFINE VARIABLE cVersion AS CHARACTER NO-UNDO.
            cFile = SEARCH("tablescope/version.txt").
            IF cFile EQ ? THEN RETURN "".
            INPUT FROM VALUE(cFile).
            IMPORT UNFORMATTED cVersion.
            INPUT CLOSE.
            RETURN TRIM(cVersion).
        END GET.

    /* poFinder is ? except in tests */
    CONSTRUCTOR PUBLIC App ( INPUT pcSettingsFile AS CHARACTER, INPUT poFinder AS ISourceFinder ):
        ASSIGN
            THIS-OBJECT:Settings    = NEW Settings(pcSettingsFile)
            THIS-OBJECT:Servers     = NEW Servers(THIS-OBJECT:Settings)
            THIS-OBJECT:Selection   = NEW Selection(THIS-OBJECT:Settings, THIS-OBJECT:Servers)
            THIS-OBJECT:Preferences = NEW Preferences(THIS-OBJECT:Settings)
            THIS-OBJECT:Marks       = NEW TableMarks(THIS-OBJECT:Settings, THIS-OBJECT:Servers, THIS-OBJECT:Selection)
            THIS-OBJECT:Connections = NEW LocalConnections(THIS-OBJECT:Settings).
        IF NOT VALID-OBJECT(poFinder) THEN
            poFinder = NEW SourceFinder(THIS-OBJECT:Servers).
        ASSIGN
            THIS-OBJECT:Connector = NEW Connector(THIS-OBJECT:Servers, THIS-OBJECT:Selection, poFinder)
            THIS-OBJECT:Monitor   = NEW Monitor(THIS-OBJECT:Servers, THIS-OBJECT:Selection, THIS-OBJECT:Preferences,
                                        THIS-OBJECT:Marks, poFinder).
    END CONSTRUCTOR.

    /* The session may go on without the app, so replies that are still to come must not do anything */
    METHOD PUBLIC VOID Close():
        THIS-OBJECT:Connector:Close().
        THIS-OBJECT:Monitor:Close().
    END METHOD.

END CLASS.
