/* The whole app without its windows, with a settings file of its own and a fake server */

USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestApp:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}

    DEFINE PUBLIC PROPERTY FileName    AS CHARACTER       NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Settings    AS Settings        NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Servers     AS Servers         NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Selection   AS Selection       NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Preferences AS Preferences     NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Marks       AS TableMarks      NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Server      AS FakeServer      NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Connector   AS Connector       NO-UNDO GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY Monitor     AS TestableMonitor NO-UNDO GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC TestApp():
        THIS-OBJECT:FileName = SESSION:TEMP-DIRECTORY + "tablescope-test-" + GUID + ".json".
        Restart().
    END CONSTRUCTOR.

    /* With this in the settings file. Apostrophes stand for quotes */
    CONSTRUCTOR PUBLIC TestApp ( INPUT pcSaved AS CHARACTER ):
        THIS-OBJECT:FileName = SESSION:TEMP-DIRECTORY + "tablescope-test-" + GUID + ".json".
        System.IO.File:WriteAllText(THIS-OBJECT:FileName, REPLACE(pcSaved, "'", '"')).
        Restart().
    END CONSTRUCTOR.

    DESTRUCTOR PUBLIC TestApp():
        OS-DELETE VALUE(THIS-OBJECT:FileName) VALUE(THIS-OBJECT:FileName + ".damaged").
    END DESTRUCTOR.

    /* Only the settings file stays */
    METHOD PUBLIC VOID Restart():
        ASSIGN
            THIS-OBJECT:Settings    = NEW Settings(THIS-OBJECT:FileName)
            THIS-OBJECT:Servers     = NEW Servers(THIS-OBJECT:Settings)
            THIS-OBJECT:Selection   = NEW Selection(THIS-OBJECT:Settings, THIS-OBJECT:Servers)
            THIS-OBJECT:Preferences = NEW Preferences(THIS-OBJECT:Settings)
            THIS-OBJECT:Marks       = NEW TableMarks(THIS-OBJECT:Settings, THIS-OBJECT:Servers, THIS-OBJECT:Selection)
            THIS-OBJECT:Server      = NEW FakeServer()
            THIS-OBJECT:Connector   = NEW Connector(THIS-OBJECT:Servers, THIS-OBJECT:Selection, THIS-OBJECT:Server)
            THIS-OBJECT:Monitor     = NEW TestableMonitor(THIS-OBJECT:Servers, THIS-OBJECT:Selection, THIS-OBJECT:Preferences,
                                          THIS-OBJECT:Marks, THIS-OBJECT:Server).
    END METHOD.

    /* Adds a server and returns its ID */
    METHOD PUBLIC CHARACTER AddServer ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE cProblem AS CHARACTER NO-UNDO.
        cProblem = THIS-OBJECT:Servers:AddServer(pcName, "http://" + pcName + ":3001", "").
        IF cProblem NE "" THEN UNDO, THROW NEW Progress.Lang.AppError(cProblem, 0).
        RETURN GetServerId(pcName).
    END METHOD.

    METHOD PUBLIC CHARACTER GetServerId ( INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 1 TO THIS-OBJECT:Servers:GetList():Length:
            IF THIS-OBJECT:Servers:GetList():GetJsonObject(i):GetCharacter("name") EQ pcName THEN
                RETURN THIS-OBJECT:Servers:GetList():GetJsonObject(i):GetCharacter("id").
        END.
        RETURN ?.
    END METHOD.

    /* A server with two databases and two sessions, on the monitor screen. Nothing is loaded yet */
    METHOD PUBLIC VOID OpenMonitor():
        THIS-OBJECT:Connector:ConnectServer(AddServer("alpha")).
        THIS-OBJECT:Server:Answer("health", "~{'status':'ok','version':'1'~}").
        THIS-OBJECT:Server:Answer("databases", "~{'databases':[~{'db_id':'sales','label':'Sales'~},~{'db_id':'stock','label':'Stock'~}]~}").
        THIS-OBJECT:Connector:ChooseDatabase("sales").
        AnswerSessions().
        THIS-OBJECT:Monitor:Open().
    END METHOD.

    METHOD PUBLIC VOID AnswerSessions():
        THIS-OBJECT:Server:Answer("sessions", "~{'sessions':[~{'session_id':7,'username':'anna','started_at':'2024-03-01T08:00:00.100Z'~},"
            + "~{'session_id':8,'username':'','started_at':'2024-03-01T09:00:00.200Z'~}]~}").
    END METHOD.

    /* Tables as name:reads:creates:updates:deletes. With a sixth part they are not counted */
    METHOD PUBLIC STATIC LONGCHAR BuildStats ( INPUT pcTables AS CHARACTER, INPUT pcMore AS CHARACTER ):
        DEFINE VARIABLE cJson  AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cTable AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        DO i = 1 TO NUM-ENTRIES(pcTables):
            cTable = ENTRY(i, pcTables).
            cJson  = cJson + (IF i EQ 1 THEN "" ELSE ",") + SUBSTITUTE(
                "~{'table_name':'&1','reads':&2,'creates':&3,'updates':&4,'deletes':&5&6~}",
                ENTRY(1, cTable, ":"), ENTRY(2, cTable, ":"), ENTRY(3, cTable, ":"), ENTRY(4, cTable, ":"), ENTRY(5, cTable, ":"),
                (IF NUM-ENTRIES(cTable, ":") GT 5 THEN ",'counted':false" ELSE "")).
        END.
        RETURN "~{'timestamp':'2024-03-01T14:22:00Z'" + pcMore + ",'tables':[" + cJson + "]~}".
    END METHOD.

    METHOD PUBLIC VOID AnswerStats ( INPUT pcTables AS CHARACTER ):
        THIS-OBJECT:Server:Answer("stats", BuildStats(pcTables, "")).
    END METHOD.

    METHOD PUBLIC VOID AnswerStats ( INPUT pcTables AS CHARACTER, INPUT pcMore AS CHARACTER ):
        THIS-OBJECT:Server:Answer("stats", BuildStats(pcTables, pcMore)).
    END METHOD.

    /* Refreshes and answers everything */
    METHOD PUBLIC VOID Load ( INPUT pcTables AS CHARACTER ):
        THIS-OBJECT:Monitor:Refresh().
        AnswerSessions().
        AnswerStats(pcTables).
    END METHOD.

    /* The rows of the page, such as "customer 5/1/0/0/6, order 0/0/0/0/0" */
    METHOD PUBLIC CHARACTER GetShown():
        DEFINE VARIABLE cShown AS CHARACTER NO-UNDO.
        THIS-OBJECT:Monitor:View:GetPage(OUTPUT TABLE ttRow).
        FOR EACH ttRow BY ttRow.position:
            cShown = cShown + (IF cShown EQ "" THEN "" ELSE ", ") + SUBSTITUTE("&1 &2/&3/&4/&5/&6", ttRow.table_name,
                ttRow.metric_value[1], ttRow.metric_value[2], ttRow.metric_value[3], ttRow.metric_value[4], ttRow.metric_value[5]).
        END.
        RETURN cShown.
    END METHOD.

    METHOD PUBLIC CHARACTER GetNames():
        DEFINE VARIABLE cNames AS CHARACTER NO-UNDO.
        THIS-OBJECT:Monitor:View:GetPage(OUTPUT TABLE ttRow).
        FOR EACH ttRow BY ttRow.position:
            cNames = cNames + (IF cNames EQ "" THEN "" ELSE ",") + ttRow.table_name.
        END.
        RETURN cNames.
    END METHOD.

    /* For each row the severities of its cells, separated by hyphens, and its own */
    METHOD PUBLIC CHARACTER GetSeverities():
        DEFINE VARIABLE cSeverities AS CHARACTER NO-UNDO.
        THIS-OBJECT:Monitor:View:GetPage(OUTPUT TABLE ttRow).
        FOR EACH ttRow BY ttRow.position:
            cSeverities = cSeverities + (IF cSeverities EQ "" THEN "" ELSE ",") + SUBSTITUTE("&1-&2-&3-&4-&5 &6",
                ttRow.cell_severity[1], ttRow.cell_severity[2], ttRow.cell_severity[3], ttRow.cell_severity[4], ttRow.cell_severity[5],
                ttRow.row_severity).
        END.
        RETURN cSeverities.
    END METHOD.

END CLASS.
