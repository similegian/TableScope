/* How the user wants to see the data */

USING Progress.Json.ObjectModel.JsonObject.
USING tablescope.JsonReader.
USING tablescope.Settings.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Preferences:

    /* In the order of the lists on screen */
    DEFINE PUBLIC STATIC PROPERTY ComparisonWindows AS CHARACTER NO-UNDO
        INITIAL "since_last_refresh,since_reset,since_database_start" GET. PRIVATE SET.
    DEFINE PUBLIC STATIC PROPERTY PageSizes AS CHARACTER NO-UNDO INITIAL "10,25,50,100" GET. PRIVATE SET.
    /* In seconds. 0 is off */
    DEFINE PUBLIC STATIC PROPERTY RefreshIntervals AS CHARACTER NO-UNDO INITIAL "0,3,5,10,30" GET. PRIVATE SET.

    DEFINE PRIVATE VARIABLE oSettings AS Settings NO-UNDO.

    DEFINE PUBLIC PROPERTY DarkMode         AS LOGICAL   NO-UNDO INITIAL FALSE         GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY ComparisonWindow AS CHARACTER NO-UNDO INITIAL "since_reset" GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY HideInactive     AS LOGICAL   NO-UNDO INITIAL FALSE         GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY PageSize         AS INTEGER   NO-UNDO INITIAL 50            GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY RefreshInterval  AS INTEGER   NO-UNDO INITIAL 0             GET. PRIVATE SET.

    /* Whether the tables can be opened to their indexes, if the database tells their reads */
    DEFINE PUBLIC PROPERTY IndexActivity    AS LOGICAL   NO-UNDO INITIAL FALSE         GET. PRIVATE SET.

    /* x,y,width,height, or blank before the window was closed for the first time */
    DEFINE PUBLIC PROPERTY WindowPlace      AS CHARACTER NO-UNDO INITIAL ""            GET. PRIVATE SET.
    DEFINE PUBLIC PROPERTY KeepOnTop        AS LOGICAL   NO-UNDO INITIAL FALSE         GET. PRIVATE SET.

    /* The monitor without everything above the table */
    DEFINE PUBLIC PROPERTY TableOnly        AS LOGICAL   NO-UNDO INITIAL FALSE         GET. PRIVATE SET.

    CONSTRUCTOR PUBLIC Preferences ( INPUT poSettings AS Settings ):

        DEFINE VARIABLE oSaved AS JsonObject NO-UNDO.
        DEFINE VARIABLE cValue AS CHARACTER  NO-UNDO.
        DEFINE VARIABLE iValue AS INT64      NO-UNDO.

        ASSIGN
            oSettings = poSettings
            oSaved    = JsonReader:GetObject(oSettings:GetValues(), "prefs")
            THIS-OBJECT:DarkMode     = JsonReader:GetFlag(oSaved, "darkMode") EQ TRUE
            THIS-OBJECT:HideInactive = JsonReader:GetFlag(oSaved, "hideInactive") EQ TRUE
            THIS-OBJECT:KeepOnTop    = JsonReader:GetFlag(oSaved, "keepOnTop") EQ TRUE
            THIS-OBJECT:TableOnly    = JsonReader:GetFlag(oSaved, "tableOnly") EQ TRUE
            THIS-OBJECT:IndexActivity = JsonReader:GetFlag(oSaved, "indexActivity") EQ TRUE.

        cValue = JsonReader:GetText(oSaved, "windowPlace").
        IF IsPlace(cValue) THEN THIS-OBJECT:WindowPlace = cValue.

        cValue = JsonReader:GetText(oSaved, "comparisonWindow").
        IF LOOKUP(cValue, ComparisonWindows) GT 0 THEN THIS-OBJECT:ComparisonWindow = cValue.
        iValue = JsonReader:GetCount(oSaved, "pageSize").
        IF LOOKUP(STRING(iValue), PageSizes) GT 0 THEN THIS-OBJECT:PageSize = INTEGER(iValue).
        iValue = JsonReader:GetCount(oSaved, "autoRefreshIntervalSeconds").
        IF LOOKUP(STRING(iValue), RefreshIntervals) GT 0 THEN THIS-OBJECT:RefreshInterval = INTEGER(iValue).

    END CONSTRUCTOR.

    METHOD PUBLIC VOID SetDarkMode ( INPUT plDark AS LOGICAL ):
        THIS-OBJECT:DarkMode = plDark.
        oSettings:SetProperty("prefs", "darkMode", plDark).
    END METHOD.

    METHOD PUBLIC VOID SetComparisonWindow ( INPUT pcWindow AS CHARACTER ):
        THIS-OBJECT:ComparisonWindow = pcWindow.
        oSettings:SetProperty("prefs", "comparisonWindow", pcWindow).
    END METHOD.

    METHOD PUBLIC VOID SetHideInactive ( INPUT plHide AS LOGICAL ):
        THIS-OBJECT:HideInactive = plHide.
        oSettings:SetProperty("prefs", "hideInactive", plHide).
    END METHOD.

    METHOD PUBLIC VOID SetIndexActivity ( INPUT plShow AS LOGICAL ):
        THIS-OBJECT:IndexActivity = plShow.
        oSettings:SetProperty("prefs", "indexActivity", plShow).
    END METHOD.

    METHOD PUBLIC VOID SetPageSize ( INPUT piSize AS INTEGER ):
        THIS-OBJECT:PageSize = piSize.
        oSettings:SetProperty("prefs", "pageSize", piSize).
    END METHOD.

    METHOD PUBLIC VOID SetRefreshInterval ( INPUT piSeconds AS INTEGER ):
        THIS-OBJECT:RefreshInterval = piSeconds.
        oSettings:SetProperty("prefs", "autoRefreshIntervalSeconds", piSeconds).
    END METHOD.

    METHOD PUBLIC VOID SetKeepOnTop ( INPUT plOnTop AS LOGICAL ):
        THIS-OBJECT:KeepOnTop = plOnTop.
        oSettings:SetProperty("prefs", "keepOnTop", plOnTop).
    END METHOD.

    METHOD PUBLIC VOID SetTableOnly ( INPUT plTableOnly AS LOGICAL ):
        THIS-OBJECT:TableOnly = plTableOnly.
        oSettings:SetProperty("prefs", "tableOnly", plTableOnly).
    END METHOD.

    METHOD PUBLIC VOID SetWindowPlace ( INPUT pcPlace AS CHARACTER ):
        IF pcPlace EQ THIS-OBJECT:WindowPlace THEN RETURN.
        THIS-OBJECT:WindowPlace = pcPlace.
        oSettings:SetProperty("prefs", "windowPlace", pcPlace).
    END METHOD.

    METHOD PRIVATE LOGICAL IsPlace ( INPUT pcPlace AS CHARACTER ):
        DEFINE VARIABLE iPart AS INTEGER NO-UNDO.
        DEFINE VARIABLE i     AS INTEGER NO-UNDO.
        IF pcPlace EQ ? OR NUM-ENTRIES(pcPlace) NE 4 THEN RETURN FALSE.
        DO i = 1 TO 4:
            iPart = INTEGER(ENTRY(i, pcPlace)).
            IF iPart EQ ? OR (i GT 2 AND iPart LE 0) THEN RETURN FALSE.
        END.
        RETURN TRUE.
        CATCH oError AS Progress.Lang.Error:
            RETURN FALSE.
        END CATCH.
    END METHOD.

END CLASS.
