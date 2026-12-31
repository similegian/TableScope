/* The pins and threshold rules of the chosen database. Without one there are none, and changes are ignored */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonDataType.
USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.TableMarks:

    {tablescope/ttRow.i &access="PRIVATE" &name="ttRow"}

    DEFINE PUBLIC STATIC PROPERTY Metrics    AS CHARACTER NO-UNDO INITIAL "reads,creates,updates,deletes,total" GET. PRIVATE SET.
    DEFINE PUBLIC STATIC PROPERTY Severities AS CHARACTER NO-UNDO INITIAL "warning,critical" GET. PRIVATE SET.

    DEFINE PRIVATE TEMP-TABLE ttPin NO-UNDO
        FIELD table_name AS CHARACTER CASE-SENSITIVE
        INDEX idx0 IS PRIMARY UNIQUE table_name.

    DEFINE PRIVATE TEMP-TABLE ttRule NO-UNDO
        FIELD metric     AS CHARACTER
        FIELD severity   AS CHARACTER
        FIELD rule_limit AS INT64
        INDEX idx0 IS PRIMARY UNIQUE metric severity.

    DEFINE PRIVATE VARIABLE oSettings  AS Settings  NO-UNDO.
    DEFINE PRIVATE VARIABLE oServers   AS Servers   NO-UNDO.
    DEFINE PRIVATE VARIABLE oSelection AS Selection NO-UNDO.
    /* The server and database that the temp-tables are of */
    DEFINE PRIVATE VARIABLE cLoaded    AS CHARACTER NO-UNDO INITIAL ?.

    CONSTRUCTOR PUBLIC TableMarks ( INPUT poSettings AS Settings, INPUT poServers AS Servers, INPUT poSelection AS Selection ):
        ASSIGN
            oSettings  = poSettings
            oServers   = poServers
            oSelection = poSelection.
    END CONSTRUCTOR.

    METHOD PUBLIC LOGICAL IsPinned ( INPUT pcTable AS CHARACTER ):
        LoadMarks().
        RETURN CAN-FIND(ttPin WHERE ttPin.table_name EQ pcTable).
    END METHOD.

    METHOD PUBLIC VOID TogglePin ( INPUT pcTable AS CHARACTER ):

        DEFINE VARIABLE oPins AS JsonArray NO-UNDO.
        DEFINE VARIABLE lPin  AS LOGICAL   NO-UNDO.

        /* What the user sees decides, not what another copy of the app did since */
        lPin = NOT IsPinned(pcTable).
        IF NOT ReloadMarks() THEN RETURN.
        FIND ttPin WHERE ttPin.table_name EQ pcTable NO-ERROR.
        IF AVAILABLE ttPin AND NOT lPin THEN
            DELETE ttPin.
        ELSE IF NOT AVAILABLE ttPin AND lPin THEN DO:
            CREATE ttPin.
            ttPin.table_name = pcTable.
        END.

        oPins = NEW JsonArray().
        FOR EACH ttPin:
            oPins:Add(ttPin.table_name).
        END.
        oSettings:SetJson("pins", cLoaded, oPins).

    END METHOD.

    /* In the order of the list on screen */
    METHOD PUBLIC JsonArray GetRules():

        DEFINE VARIABLE oRules AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oRule  AS JsonObject NO-UNDO.

        LoadMarks().
        oRules = NEW JsonArray().
        FOR EACH ttRule BY ttRule.metric BY ttRule.severity:
            oRule = NEW JsonObject().
            oRule:Add("metric",   ttRule.metric).
            oRule:Add("severity", ttRule.severity).
            oRule:Add("limit",    ttRule.rule_limit).
            oRules:Add(oRule).
        END.
        RETURN oRules.

    END METHOD.

    /* Replaces a rule with the same metric and severity */
    METHOD PUBLIC VOID SaveRule ( INPUT pcMetric AS CHARACTER, INPUT pcSeverity AS CHARACTER, INPUT piLimit AS INT64 ):
        IF NOT ReloadMarks() THEN RETURN.
        FIND ttRule WHERE ttRule.metric EQ pcMetric AND ttRule.severity EQ pcSeverity NO-ERROR.
        IF NOT AVAILABLE ttRule THEN CREATE ttRule.
        ASSIGN
            ttRule.metric     = pcMetric
            ttRule.severity   = pcSeverity
            ttRule.rule_limit = piLimit.
        oSettings:SetJson("thresholds", cLoaded, GetRules()).
    END METHOD.

    METHOD PUBLIC VOID RemoveRule ( INPUT pcMetric AS CHARACTER, INPUT pcSeverity AS CHARACTER ):
        IF NOT ReloadMarks() THEN RETURN.
        FIND ttRule WHERE ttRule.metric EQ pcMetric AND ttRule.severity EQ pcSeverity NO-ERROR.
        IF NOT AVAILABLE ttRule THEN RETURN.
        DELETE ttRule.
        oSettings:SetJson("thresholds", cLoaded, GetRules()).
    END METHOD.

    /* Sets the pins and severities. All rows at once, because a call for each value takes too long with thousands of tables */
    METHOD PUBLIC VOID MarkRows ( INPUT-OUTPUT TABLE FOR ttRow ):

        DEFINE VARIABLE i AS INTEGER NO-UNDO.

        LoadMarks().
        FOR EACH ttPin:
            FIND ttRow WHERE ttRow.table_name EQ ttPin.table_name NO-ERROR.
            IF AVAILABLE ttRow THEN ttRow.pinned = TRUE.
        END.
        FOR EACH ttRule:
            i = LOOKUP(ttRule.metric, Metrics).
            FOR EACH ttRow WHERE ttRow.metric_value[i] GE ttRule.rule_limit:
                IF ttRow.cell_severity[i] NE "critical" THEN ttRow.cell_severity[i] = ttRule.severity.
                IF ttRow.row_severity NE "critical" THEN ttRow.row_severity = ttRule.severity.
            END.
        END.

    END METHOD.

    /* What the user typed, or ? if it is not a positive whole number */
    METHOD PUBLIC STATIC INT64 ParseLimit ( INPUT pcText AS CHARACTER ):
        DEFINE VARIABLE cDigits AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iLimit  AS INT64     NO-UNDO.
        cDigits = TRIM(REPLACE(pcText, ",", "")).
        IF cDigits EQ "" OR TRIM(cDigits, "0123456789") NE "" THEN RETURN ?.
        iLimit = INT64(cDigits) NO-ERROR.
        RETURN (IF ERROR-STATUS:ERROR OR iLimit LE 0 THEN ? ELSE iLimit).
    END METHOD.

    /* Before every change, because the whole list is saved and another copy of the app may have changed it */
    METHOD PRIVATE LOGICAL ReloadMarks():
        oSettings:ReloadFile().
        cLoaded = ?.
        RETURN LoadMarks().
    END METHOD.

    /* Returns false if no database is chosen */
    METHOD PRIVATE LOGICAL LoadMarks():

        DEFINE VARIABLE cKey      AS CHARACTER  NO-UNDO INITIAL "".
        DEFINE VARIABLE oList     AS JsonArray  NO-UNDO.
        DEFINE VARIABLE oRule     AS JsonObject NO-UNDO.
        DEFINE VARIABLE cPin      AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cMetric   AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE cSeverity AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE i         AS INTEGER    NO-UNDO.

        IF oServers:ActiveId NE ? AND oSelection:DatabaseId NE ? THEN
            cKey = oServers:ActiveId + "::" + oSelection:DatabaseId.
        IF cKey EQ cLoaded THEN RETURN cKey NE "".

        EMPTY TEMP-TABLE ttPin.
        EMPTY TEMP-TABLE ttRule.
        cLoaded = cKey.
        IF cKey EQ "" THEN RETURN FALSE.

        oList = JsonReader:GetArray(JsonReader:GetObject(oSettings:GetValues(), "pins"), cKey).
        IF VALID-OBJECT(oList) THEN
            DO i = 1 TO oList:Length:
                IF oList:GetType(i) NE JsonDataType:STRING THEN NEXT.
                cPin = oList:GetCharacter(i).
                IF CAN-FIND(ttPin WHERE ttPin.table_name EQ cPin) THEN NEXT.
                CREATE ttPin.
                ttPin.table_name = cPin.
            END.

        oList = JsonReader:GetArray(JsonReader:GetObject(oSettings:GetValues(), "thresholds"), cKey).
        IF VALID-OBJECT(oList) THEN
            DO i = 1 TO oList:Length:
                ASSIGN
                    oRule     = JsonReader:GetObject(oList, i)
                    cMetric   = JsonReader:GetText(oRule, "metric")
                    cSeverity = JsonReader:GetText(oRule, "severity").
                IF LOOKUP(cMetric, Metrics) GT 0 AND LOOKUP(cSeverity, Severities) GT 0 AND JsonReader:GetCount(oRule, "limit") GT 0
                    AND NOT CAN-FIND(ttRule WHERE ttRule.metric EQ cMetric AND ttRule.severity EQ cSeverity) THEN DO:
                    CREATE ttRule.
                    ASSIGN
                        ttRule.metric     = cMetric
                        ttRule.severity   = cSeverity
                        ttRule.rule_limit = JsonReader:GetCount(oRule, "limit").
                END.
            END.
        RETURN TRUE.

    END METHOD.

END CLASS.
