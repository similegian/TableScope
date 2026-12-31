/* The saved settings, in one JSON file. The app has to keep working when the file is damaged or cannot be written */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonConstruct.
USING Progress.Json.ObjectModel.JsonObject.
USING Progress.Json.ObjectModel.ObjectModelParser.
USING tablescope.JsonReader.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.Settings:

    /* Raise this when a saved format changes, and convert older data in the constructor */
    DEFINE PRIVATE STATIC PROPERTY FormatVersion AS INTEGER NO-UNDO INITIAL 1 GET. SET.

    DEFINE PRIVATE VARIABLE cFile    AS CHARACTER  NO-UNDO.
    DEFINE PRIVATE VARIABLE oValues  AS JsonObject NO-UNDO.
    DEFINE PRIVATE VARIABLE lUnsaved AS LOGICAL    NO-UNDO.

    /* True once a change could not be saved, until the user dismisses the warning */
    DEFINE PUBLIC PROPERTY ShowSaveWarning AS LOGICAL NO-UNDO GET. PRIVATE SET.
    DEFINE PRIVATE VARIABLE lDismissed AS LOGICAL NO-UNDO.

    CONSTRUCTOR PUBLIC Settings ( INPUT pcFile AS CHARACTER ):
        cFile   = pcFile.
        oValues = LoadFile().
        IF NOT VALID-OBJECT(oValues) THEN DO:
            /* Damaged. The next change replaces the file, so keep what is in it */
            System.IO.File:Copy(cFile, cFile + ".damaged", TRUE) NO-ERROR.
            oValues = NEW JsonObject().
        END.
    END CONSTRUCTOR.

    METHOD PUBLIC STATIC CHARACTER GetDefaultFile():
        RETURN System.IO.Path:Combine(
            System.Environment:GetFolderPath(System.Environment+SpecialFolder:ApplicationData), "TableScope\settings.json").
    END METHOD.

    /* Only for reading */
    METHOD PUBLIC JsonObject GetValues():
        RETURN oValues.
    END METHOD.

    METHOD PUBLIC VOID DismissSaveWarning():
        ASSIGN
            lDismissed                  = TRUE
            THIS-OBJECT:ShowSaveWarning = FALSE.
    END METHOD.

    /* ? removes the value */
    METHOD PUBLIC VOID SetText ( INPUT pcName AS CHARACTER, INPUT pcValue AS CHARACTER ):
        ReloadFile().
        IF oValues:Has(pcName) THEN oValues:Remove(pcName).
        IF pcValue NE ? THEN oValues:Add(pcName, pcValue).
        SaveAll().
    END METHOD.

    METHOD PUBLIC VOID SetJson ( INPUT pcName AS CHARACTER, INPUT poValue AS JsonConstruct ):
        ReloadFile().
        SetValue(oValues, pcName, poValue).
        SaveAll().
    END METHOD.

    /* For values that belong to one database: pcName holds an object with a property for each of them */
    METHOD PUBLIC VOID SetJson ( INPUT pcName AS CHARACTER, INPUT pcProperty AS CHARACTER, INPUT poValue AS JsonConstruct ):
        ReloadFile().
        IF NOT VALID-OBJECT(JsonReader:GetObject(oValues, pcName)) THEN
            SetValue(oValues, pcName, NEW JsonObject()).
        SetValue(oValues:GetJsonObject(pcName), pcProperty, poValue).
        SaveAll().
    END METHOD.

    METHOD PRIVATE VOID SetValue ( INPUT poTarget AS JsonObject, INPUT pcName AS CHARACTER, INPUT poValue AS JsonConstruct ):
        IF poTarget:Has(pcName) THEN poTarget:Remove(pcName).
        IF NOT VALID-OBJECT(poValue) THEN RETURN.
        IF TYPE-OF(poValue, JsonArray) THEN
            poTarget:Add(pcName, CAST(poValue, JsonArray)).
        ELSE
            poTarget:Add(pcName, CAST(poValue, JsonObject)).
    END METHOD.

    /* Another copy of the app may have saved something since, so change only one value of what is there now */
    METHOD PRIVATE VOID ReloadFile():
        DEFINE VARIABLE oSaved AS JsonObject NO-UNDO.
        IF lUnsaved THEN RETURN.
        oSaved = LoadFile().
        IF VALID-OBJECT(oSaved) AND System.IO.File:Exists(cFile) THEN oValues = oSaved.
    END METHOD.

    /* Returns ? if there is a file, but it cannot be used */
    METHOD PRIVATE JsonObject LoadFile():
        IF NOT System.IO.File:Exists(cFile) THEN
            RETURN NEW JsonObject().
        RETURN CAST(NEW ObjectModelParser():ParseFile(cFile), JsonObject).
        CATCH oError AS Progress.Lang.Error:
            RETURN ?.
        END CATCH.
    END METHOD.

    METHOD PRIVATE VOID SaveAll():

        DEFINE VARIABLE cNew AS CHARACTER NO-UNDO.

        IF oValues:Has("version") THEN oValues:Remove("version").
        oValues:Add("version", FormatVersion).

        /* A new file that then takes the place of the old one, so that a failure never leaves half a file */
        cNew = cFile + "." + GUID + ".new".
        System.IO.Directory:CreateDirectory(System.IO.Path:GetDirectoryName(cFile)).
        oValues:WriteFile(cNew, TRUE, "UTF-8").
        IF System.IO.File:Exists(cFile) THEN
            System.IO.File:Replace(cNew, cFile, ?).
        ELSE
            System.IO.File:Move(cNew, cFile).
        lUnsaved = FALSE.

        CATCH oError AS Progress.Lang.Error:
            ASSIGN
                lUnsaved                    = TRUE
                THIS-OBJECT:ShowSaveWarning = NOT lDismissed.
            OS-DELETE VALUE(cNew).
        END CATCH.

    END METHOD.

END CLASS.
