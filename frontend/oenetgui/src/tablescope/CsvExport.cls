/* The rows as a file for spreadsheets */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.CsvExport:

    {tablescope/ttRow.i &access="PRIVATE STATIC" &name="ttRow"}

    METHOD PUBLIC STATIC LONGCHAR BuildCsv ( INPUT TABLE FOR ttRow ):

        DEFINE VARIABLE lcCsv AS LONGCHAR  NO-UNDO.
        DEFINE VARIABLE cLine AS CHARACTER NO-UNDO.
        DEFINE VARIABLE i     AS INTEGER   NO-UNDO.

        FIX-CODEPAGE(lcCsv) = "UTF-8".
        lcCsv = "Table,Reads,Creates,Updates,Deletes,Total,Threshold".
        FOR EACH ttRow BY ttRow.position:
            cLine = EscapeText(ttRow.table_name).
            /* Blank if not counted, because 0 would say that there was no activity */
            DO i = 1 TO 5:
                cLine = cLine + "," + (IF ttRow.counted THEN STRING(ttRow.metric_value[i]) ELSE "").
            END.
            cLine = cLine + "," + (IF ttRow.row_severity EQ "critical" THEN "Critical"
                                   ELSE IF ttRow.row_severity EQ "warning" THEN "Warning"
                                   ELSE "None").
            lcCsv = lcCsv + CHR(10) + cLine.
        END.
        RETURN lcCsv.

    END METHOD.

    METHOD PUBLIC STATIC CHARACTER BuildFileName
        ( INPUT pcServer    AS CHARACTER,
          INPUT pcDatabase  AS CHARACTER,
          INPUT pcWindow    AS CHARACTER,
          INPUT piSession   AS INT64,
          INPUT pcTimestamp AS CHARACTER,
          INPUT plStale     AS LOGICAL ):
        RETURN "tablescope_" + CleanName(pcServer) + "_" + CleanName(pcDatabase) + "_" + pcWindow + "_"
            + (IF piSession EQ ? THEN "all-sessions" ELSE "session-" + STRING(piSession)) + "_"
            + CleanName(pcTimestamp) + (IF plStale THEN "_STALE" ELSE "") + ".csv".
    END METHOD.

    METHOD PRIVATE STATIC CHARACTER EscapeText ( INPUT pcText AS CHARACTER ):
        /* A spreadsheet would run text that starts with one of these as a formula. The apostrophe makes it plain text */
        IF INDEX("=+-@" + CHR(9) + CHR(13), SUBSTRING(pcText, 1, 1)) GT 0 THEN
            pcText = "'" + pcText.
        IF INDEX(pcText, '"') GT 0 OR INDEX(pcText, ",") GT 0 OR INDEX(pcText, CHR(10)) GT 0 OR INDEX(pcText, CHR(13)) GT 0 THEN
            pcText = '"' + REPLACE(pcText, '"', '""') + '"'.
        RETURN pcText.
    END METHOD.

    /* Only letters, digits and single hyphens */
    METHOD PRIVATE STATIC CHARACTER CleanName ( INPUT pcText AS CHARACTER ):
        DEFINE VARIABLE cName AS CHARACTER NO-UNDO.
        cName = TRIM(System.Text.RegularExpressions.Regex:Replace(LC(pcText), "[^a-z0-9]+", "-"), "-").
        RETURN (IF cName EQ "" THEN "unknown" ELSE cName).
    END METHOD.

END CLASS.
