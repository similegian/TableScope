/* A request that does not come from PASOE */

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS FakeWebRequest INHERITS OpenEdge.Web.WebRequest:

    DEFINE PRIVATE VARIABLE cDbId AS CHARACTER NO-UNDO.

    DEFINE OVERRIDE PUBLIC PROPERTY UriTemplate AS CHARACTER NO-UNDO
        GET.
        PROTECTED SET.

    /* Read-only in the base class */
    DEFINE OVERRIDE PUBLIC PROPERTY URI AS OpenEdge.Net.URI NO-UNDO
        GET.
        SET.

    CONSTRUCTOR PUBLIC FakeWebRequest
        ( INPUT pcUriTemplate AS CHARACTER,
          INPUT pcDbId        AS CHARACTER,
          INPUT pcQuery       AS CHARACTER ):
        SUPER().
        ASSIGN
            THIS-OBJECT:UriTemplate = pcUriTemplate
            cDbId                   = pcDbId
            THIS-OBJECT:URI         = OpenEdge.Net.URI:Parse("http://localhost/api" + pcQuery).
    END CONSTRUCTOR.

    METHOD OVERRIDE PUBLIC CHARACTER GetPathParameter ( INPUT pcName AS CHARACTER ):
        RETURN (IF pcName EQ "db_id" THEN cDbId ELSE "").
    END METHOD.

END CLASS.
