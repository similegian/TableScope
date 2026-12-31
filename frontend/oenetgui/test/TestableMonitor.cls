USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TestableMonitor INHERITS Monitor:

    DEFINE PUBLIC PROPERTY Clock AS DATETIME NO-UNDO GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC TestableMonitor
        ( INPUT poServers AS Servers, INPUT poSelection AS Selection, INPUT poPreferences AS Preferences,
          INPUT poMarks AS TableMarks, INPUT poFinder AS ISourceFinder ):
        SUPER(poServers, poSelection, poPreferences, poMarks, poFinder).
        THIS-OBJECT:Clock = DATETIME(3, 1, 2024, 12, 0, 0).
    END CONSTRUCTOR.

    METHOD PUBLIC VOID PassSeconds ( INPUT piSeconds AS INTEGER ):
        DEFINE VARIABLE i AS INTEGER NO-UNDO.
        DO i = 1 TO piSeconds:
            THIS-OBJECT:Clock = ADD-INTERVAL(THIS-OBJECT:Clock, 1, "seconds").
            Tick(THIS-OBJECT:Clock).
        END.
    END METHOD.

    /* The timer was late */
    METHOD PUBLIC VOID JumpSeconds ( INPUT piSeconds AS INTEGER ):
        THIS-OBJECT:Clock = ADD-INTERVAL(THIS-OBJECT:Clock, piSeconds, "seconds").
        Tick(THIS-OBJECT:Clock).
    END METHOD.

    METHOD OVERRIDE PROTECTED DATETIME GetNow():
        RETURN THIS-OBJECT:Clock.
    END METHOD.

END CLASS.
