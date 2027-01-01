/* A table of the monitored database with its activity in the chosen window.
   The fields with an extent are in the order of TableMarks:Metrics. */
DEFINE {&access} TEMP-TABLE {&name} NO-UNDO
    FIELD position      AS INTEGER
    FIELD table_name    AS CHARACTER CASE-SENSITIVE
    FIELD sort_name     AS CHARACTER
    FIELD metric_value  AS INT64     EXTENT 5
    FIELD cell_severity AS CHARACTER EXTENT 5
    FIELD row_severity  AS CHARACTER
    /* If not, the zeros mean nothing */
    FIELD counted       AS LOGICAL
    FIELD pinned        AS LOGICAL
    /* One of its indexes was read, which counts as activity too */
    FIELD index_active  AS LOGICAL
    INDEX idx0 IS PRIMARY UNIQUE table_name
    INDEX idx1 position.
