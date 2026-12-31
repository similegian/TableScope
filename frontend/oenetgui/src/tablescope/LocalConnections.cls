/* The databases that this session is connected to. New connections are made with the dialog of the OpenEdge tools, which is not
   documented and comes from the user's own installation */

USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.
USING tablescope.Settings.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.LocalConnections:

    DEFINE PRIVATE VARIABLE oSettings AS Settings NO-UNDO.

    DEFINE PUBLIC PROPERTY CanConnect AS LOGICAL NO-UNDO
        GET():
            RETURN SEARCH("adecomm/_dbconnx.r") NE ? OR SEARCH("adecomm/_dbconnx.p") NE ?.
        END GET.

    CONSTRUCTOR PUBLIC LocalConnections ( INPUT poSettings AS Settings ):
        oSettings = poSettings.
    END CONSTRUCTOR.

    /* The logical names, separated by commas. NUM-DBS still counts a database that has been stopped */
    METHOD PUBLIC CHARACTER GetNames():
        DEFINE VARIABLE cNames AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i      AS INTEGER   NO-UNDO.
        DO i = 1 TO NUM-DBS:
            IF CONNECTED(LDBNAME(i)) THEN
                cNames = cNames + (IF cNames EQ "" THEN "" ELSE ",") + LDBNAME(i).
        END.
        RETURN cNames.
    END METHOD.

    /* Asks the user for a database. Returns false if none was connected */
    METHOD PUBLIC LOGICAL ConnectDatabase():

        DEFINE VARIABLE oLast        AS JsonObject NO-UNDO.
        DEFINE VARIABLE cDatabase    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cLogicalName AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cType        AS CHARACTER  NO-UNDO INITIAL "PROGRESS".
        /* The dialog would start in single-user mode, which locks others out */
        DEFINE VARIABLE lMultiUser   AS LOGICAL    NO-UNDO INITIAL TRUE.
        DEFINE VARIABLE cNetwork     AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cHost        AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cPort        AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cUser        AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cPassword    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cTriggers    AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cFile        AS CHARACTER  NO-UNDO.
        /* Without this, a wrong port blocks the app for more than a minute. As a startup parameter it has no effect */
        DEFINE VARIABLE cMore        AS CHARACTER  NO-UNDO INITIAL "-ct 1".
        DEFINE VARIABLE cArguments   AS CHARACTER  NO-UNDO.

        ASSIGN
            oLast        = JsonReader:GetObject(oSettings:GetValues(), "lastConnection")
            cDatabase    = GetSaved(oLast, "database")
            cLogicalName = GetSaved(oLast, "logicalName")
            cHost        = GetSaved(oLast, "host")
            cPort        = GetSaved(oLast, "port").
        /* With a network, OpenEdge asks for a host and port, which a database on this computer does not need */
        IF cHost NE "" THEN cNetwork = "TCP".
        IF CONNECTED(cLogicalName) THEN
            ASSIGN
                cDatabase    = ""
                cLogicalName = "".

        RUN adecomm/_dbconnx.p (TRUE, INPUT-OUTPUT cDatabase, INPUT-OUTPUT cLogicalName, INPUT-OUTPUT cType,
            INPUT-OUTPUT lMultiUser, INPUT-OUTPUT cNetwork, INPUT-OUTPUT cHost, INPUT-OUTPUT cPort, INPUT-OUTPUT cUser,
            INPUT-OUTPUT cPassword, INPUT-OUTPUT cTriggers, INPUT-OUTPUT cFile, INPUT-OUTPUT cMore, OUTPUT cArguments).
        IF cLogicalName EQ ? OR cLogicalName EQ "" OR NOT CONNECTED(cLogicalName) THEN RETURN FALSE.

        RememberConnection(cDatabase, cLogicalName, cHost, cPort).
        RETURN TRUE.

    END METHOD.

    METHOD PUBLIC VOID DisconnectDatabase ( INPUT pcLogicalName AS CHARACTER ):
        DISCONNECT VALUE(pcLogicalName) NO-ERROR.
    END METHOD.

    /* To fill in the dialog the next time. Never the user name, the password or other parameters */
    METHOD PROTECTED VOID RememberConnection
        ( INPUT pcDatabase    AS CHARACTER,
          INPUT pcLogicalName AS CHARACTER,
          INPUT pcHost        AS CHARACTER,
          INPUT pcPort        AS CHARACTER ):
        DEFINE VARIABLE oLast AS JsonObject NO-UNDO.
        oLast = NEW JsonObject().
        oLast:Add("database",    pcDatabase).
        oLast:Add("logicalName", pcLogicalName).
        oLast:Add("host",        pcHost).
        oLast:Add("port",        pcPort).
        oSettings:SetJson("lastConnection", oLast).
    END METHOD.

    METHOD PRIVATE CHARACTER GetSaved ( INPUT poLast AS JsonObject, INPUT pcName AS CHARACTER ):
        DEFINE VARIABLE cValue AS CHARACTER NO-UNDO.
        cValue = JsonReader:GetText(poLast, pcName).
        RETURN (IF cValue EQ ? THEN "" ELSE cValue).
    END METHOD.

END CLASS.
