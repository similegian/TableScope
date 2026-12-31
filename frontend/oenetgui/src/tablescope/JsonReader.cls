/* Reads JSON that may have anything in it. Everything returns ? if the value is missing or of another kind */

USING Progress.Json.ObjectModel.JsonArray.
USING Progress.Json.ObjectModel.JsonDataType.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.JsonReader:

    METHOD PUBLIC STATIC CHARACTER GetText ( INPUT poObject AS JsonObject, INPUT pcName AS CHARACTER ):
        RETURN (IF HasType(poObject, pcName, JsonDataType:STRING) THEN poObject:GetCharacter(pcName) ELSE ?).
    END METHOD.

    METHOD PUBLIC STATIC LOGICAL GetFlag ( INPUT poObject AS JsonObject, INPUT pcName AS CHARACTER ):
        RETURN (IF HasType(poObject, pcName, JsonDataType:BOOLEAN) THEN poObject:GetLogical(pcName) ELSE ?).
    END METHOD.

    /* An integer of 0 or more. ? if it does not fit into an INT64 */
    METHOD PUBLIC STATIC INT64 GetCount ( INPUT poObject AS JsonObject, INPUT pcName AS CHARACTER ):

        DEFINE VARIABLE deValue AS DECIMAL NO-UNDO.

        IF NOT HasType(poObject, pcName, JsonDataType:NUMBER) THEN
            RETURN ?.
        deValue = poObject:GetDecimal(pcName).
        RETURN (IF deValue GE 0 AND deValue EQ TRUNCATE(deValue, 0) THEN INT64(deValue) ELSE ?).

        CATCH oError AS Progress.Lang.Error:
            RETURN ?.
        END CATCH.

    END METHOD.

    METHOD PUBLIC STATIC JsonObject GetObject ( INPUT poObject AS JsonObject, INPUT pcName AS CHARACTER ):
        RETURN (IF HasType(poObject, pcName, JsonDataType:OBJECT) THEN poObject:GetJsonObject(pcName) ELSE ?).
    END METHOD.

    METHOD PUBLIC STATIC JsonArray GetArray ( INPUT poObject AS JsonObject, INPUT pcName AS CHARACTER ):
        RETURN (IF HasType(poObject, pcName, JsonDataType:ARRAY) THEN poObject:GetJsonArray(pcName) ELSE ?).
    END METHOD.

    METHOD PUBLIC STATIC JsonObject GetObject ( INPUT poArray AS JsonArray, INPUT piIndex AS INTEGER ):
        RETURN (IF poArray:GetType(piIndex) EQ JsonDataType:OBJECT THEN poArray:GetJsonObject(piIndex) ELSE ?).
    END METHOD.

    METHOD PRIVATE STATIC LOGICAL HasType
        ( INPUT poObject AS JsonObject,
          INPUT pcName   AS CHARACTER,
          INPUT piType   AS INTEGER ):
        RETURN VALID-OBJECT(poObject) AND poObject:Has(pcName) AND poObject:GetType(pcName) EQ piType.
    END METHOD.

END CLASS.
