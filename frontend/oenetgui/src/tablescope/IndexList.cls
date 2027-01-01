/* The names and fields of the indexes of a database, and which tables are open to show them */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonDataType.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.IndexList:

    {tablescope/ttIndex.i &access="PRIVATE" &name="ttIndex"}

    /* The indexes are read when a table is opened, because there are many more than the user looks at */
    DEFINE PRIVATE TEMP-TABLE ttTable NO-UNDO
        FIELD table_name AS CHARACTER CASE-SENSITIVE
        FIELD list       AS Progress.Lang.Object
        INDEX idx0 IS PRIMARY UNIQUE table_name.

    DEFINE PRIVATE TEMP-TABLE ttOpen NO-UNDO
        FIELD table_name AS CHARACTER CASE-SENSITIVE
        INDEX idx0 IS PRIMARY UNIQUE table_name.

    DEFINE PUBLIC PROPERTY Loaded AS LOGICAL NO-UNDO GET. PRIVATE SET.

    /* Takes the answer of the server. Throws an error and keeps nothing if it is damaged */
    METHOD PUBLIC VOID SetList ( INPUT poBody AS JsonObject ):

        DEFINE VARIABLE oTables AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oTable  AS JsonObject NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER    NO-UNDO.

        THIS-OBJECT:Clear().
        oTables = JsonReader:GetArray(poBody, "tables").
        IF NOT VALID-OBJECT(oTables) THEN
            UNDO, THROW NEW Progress.Lang.AppError("Invalid list of indexes", 0).
        DO i = 1 TO oTables:Length:
            oTable = JsonReader:GetObject(oTables, i).
            IF JsonReader:GetText(oTable, "table_name") EQ ? OR NOT VALID-OBJECT(JsonReader:GetArray(oTable, "indexes")) THEN DO:
                THIS-OBJECT:Clear().
                UNDO, THROW NEW Progress.Lang.AppError("Invalid list of indexes", 0).
            END.
            CREATE ttTable.
            ASSIGN
                ttTable.table_name = JsonReader:GetText(oTable, "table_name")
                ttTable.list       = oTable:GetJsonArray("indexes").
        END.
        THIS-OBJECT:Loaded = TRUE.

    END METHOD.

    /* The open tables stay */
    METHOD PUBLIC VOID Clear():
        EMPTY TEMP-TABLE ttTable.
        THIS-OBJECT:Loaded = FALSE.
    END METHOD.

    METHOD PUBLIC LOGICAL IsOpen ( INPUT pcTable AS CHARACTER ):
        RETURN CAN-FIND(ttOpen WHERE ttOpen.table_name EQ pcTable).
    END METHOD.

    METHOD PUBLIC VOID Toggle ( INPUT pcTable AS CHARACTER ):
        FIND ttOpen WHERE ttOpen.table_name EQ pcTable NO-ERROR.
        IF AVAILABLE ttOpen THEN
            DELETE ttOpen.
        ELSE DO:
            CREATE ttOpen.
            ttOpen.table_name = pcTable.
        END.
    END METHOD.

    METHOD PUBLIC VOID CloseAll():
        EMPTY TEMP-TABLE ttOpen.
    END METHOD.

    /* The indexes of one table, without reads. Entries without a name are left out. False if the table is not in the list */
    METHOD PUBLIC LOGICAL GetIndexes ( INPUT pcTable AS CHARACTER, OUTPUT TABLE FOR ttIndex ):

        DEFINE VARIABLE oList   AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oIndex  AS JsonObject NO-UNDO.
        DEFINE VARIABLE oFields AS JsonArray  NO-UNDO.
        DEFINE VARIABLE cName   AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE i       AS INTEGER    NO-UNDO.
        DEFINE VARIABLE k       AS INTEGER    NO-UNDO.

        EMPTY TEMP-TABLE ttIndex.
        FIND ttTable WHERE ttTable.table_name EQ pcTable NO-ERROR.
        IF NOT AVAILABLE ttTable THEN RETURN FALSE.

        oList = CAST(ttTable.list, JsonArray).
        DO i = 1 TO oList:Length:
            ASSIGN
                oIndex = JsonReader:GetObject(oList, i)
                cName  = JsonReader:GetText(oIndex, "index_name").
            IF cName EQ ? OR cName EQ "" OR CAN-FIND(ttIndex WHERE ttIndex.index_name EQ cName) THEN NEXT.
            CREATE ttIndex.
            ASSIGN
                ttIndex.index_name = cName
                ttIndex.is_primary = JsonReader:GetFlag(oIndex, "primary") EQ TRUE
                ttIndex.is_unique  = JsonReader:GetFlag(oIndex, "unique") EQ TRUE
                oFields            = JsonReader:GetArray(oIndex, "fields").
            IF VALID-OBJECT(oFields) THEN
                DO k = 1 TO oFields:Length:
                    IF oFields:GetType(k) EQ JsonDataType:STRING THEN
                        ttIndex.field_names = ttIndex.field_names + (IF ttIndex.field_names EQ "" THEN "" ELSE ", ")
                            + oFields:GetCharacter(k).
                END.
        END.
        RETURN TRUE.

    END METHOD.

END CLASS.
