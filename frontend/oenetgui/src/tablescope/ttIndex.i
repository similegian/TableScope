/* An index of one table, with its reads in the chosen window */
DEFINE {&access} TEMP-TABLE {&name} NO-UNDO
    FIELD position    AS INTEGER
    FIELD index_name  AS CHARACTER CASE-SENSITIVE
    FIELD is_primary  AS LOGICAL
    FIELD is_unique   AS LOGICAL
    /* Separated by ", " */
    FIELD field_names AS CHARACTER
    /* ? if there are no numbers to compare with */
    FIELD reads       AS INT64 INITIAL ?
    FIELD sort_reads  AS INT64
    FIELD counted     AS LOGICAL INITIAL TRUE
    INDEX idx0 IS PRIMARY UNIQUE index_name
    INDEX idx1 position.
