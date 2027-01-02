 /*------------------------------------------------------------------------
    File        : TableScopeHandler
    Purpose     : REST web handler for the TableScope API
    Syntax      :
    Description : Routes /api requests to the appropriate serve method.
                  The bodies come from api.ResponseBuilder.
    Author(s)   : SiL
    Created     : Sat Mar 14 14:40:23 AEST 2026
    Notes       :
  ----------------------------------------------------------------------*/

USING api.ResponseBuilder.
USING OpenEdge.Web.WebResponse.
USING OpenEdge.Web.WebResponseWriter.
USING OpenEdge.Net.HTTP.IHttpResponse.
USING OpenEdge.Net.HTTP.StatusCodeEnum.
USING OpenEdge.Web.WebHandler.
USING Progress.Json.ObjectModel.JsonObject.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS TableScopeHandler INHERITS WebHandler:

    /* The tests replace it */
    DEFINE PROTECTED PROPERTY Responses AS ResponseBuilder NO-UNDO
        GET.
        SET.

    CONSTRUCTOR PUBLIC TableScopeHandler():
        THIS-OBJECT:Responses = NEW ResponseBuilder().
    END CONSTRUCTOR.

    /*------------------------------------------------------------------------------
      Purpose: Handler for unsupported methods - returns 405.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleNotAllowedMethod
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:MethodNotAllowed, "Method not allowed").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Handler for unknown methods - returns 501.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleNotImplemented
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotImplemented, "Not implemented").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Handler for unexpected errors - returns 500.
      Notes:   The base class writes the details to the agent log. The client gets
               only a general message, because the details can reveal internals.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleException
        ( INPUT poError   AS Progress.Lang.Error,
          INPUT poRequest AS OpenEdge.Web.IWebRequest ):
        SUPER:HandleException(poError, poRequest).
        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:InternalServerError, "Internal server error").
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Main GET handler - routes by UriTemplate.
    ------------------------------------------------------------------------------*/
    METHOD OVERRIDE PROTECTED INTEGER HandleGet
        ( INPUT poRequest AS OpenEdge.Web.IWebRequest ):

        DEFINE VARIABLE cDbId           AS CHARACTER NO-UNDO.
        DEFINE VARIABLE cSessionIdParam AS CHARACTER NO-UNDO.
        DEFINE VARIABLE iSessionId      AS INTEGER   NO-UNDO.
        DEFINE VARIABLE lIndexes        AS LOGICAL   NO-UNDO.

        CASE poRequest:UriTemplate:

            WHEN "/api/health" THEN
                RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetHealth(), StatusCodeEnum:OK).

            WHEN "/api/databases" THEN
                RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetDatabases(), StatusCodeEnum:OK).

            WHEN "/api/databases/~{db_id~}/sessions" THEN DO:
                cDbId = poRequest:GetPathParameter("db_id").
                IF NOT CONNECTED(cDbId) THEN
                    RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Database not found").
                RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetSessions(cDbId), StatusCodeEnum:OK).
            END.

            WHEN "/api/databases/~{db_id~}/indexes" THEN DO:
                cDbId = poRequest:GetPathParameter("db_id").
                IF NOT CONNECTED(cDbId) THEN
                    RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Database not found").
                RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetIndexes(cDbId), StatusCodeEnum:OK).
            END.

            WHEN "/api/databases/~{db_id~}/stats" THEN DO:
                cDbId = poRequest:GetPathParameter("db_id").
                IF NOT CONNECTED(cDbId) THEN
                    RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Database not found").

                cSessionIdParam = poRequest:URI:GetQueryValue("session_id").
                lIndexes = poRequest:URI:GetQueryValue("indexes") EQ "true".
                IF cSessionIdParam NE ? THEN DO:
                    /* INTEGER() rounds decimals, so only digits are let through */
                    ASSIGN iSessionId = INTEGER(cSessionIdParam) NO-ERROR.
                    IF ERROR-STATUS:ERROR OR iSessionId LE 0 OR TRIM(cSessionIdParam, "0123456789") NE "" THEN
                        RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:BadRequest, "Invalid session_id").
                    RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetSessionStats(cDbId, iSessionId, lIndexes), StatusCodeEnum:OK).
                END.
                ELSE
                    RETURN THIS-OBJECT:WriteJsonResponse(THIS-OBJECT:Responses:GetStats(cDbId, lIndexes), StatusCodeEnum:OK).
            END.

            OTHERWISE
                RETURN THIS-OBJECT:WriteErrorResponse(StatusCodeEnum:NotFound, "Not found").

        END CASE.

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Write a JSON body response with the given status code.
      Notes:   Returns 0, which tells PASOE that the response has been sent. For any
               other value PASOE tries to send that status itself, and breaks the
               connection because it is too late for that.
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER WriteJsonResponse
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):
        THIS-OBJECT:SendJson(oBody, eStatus).
        RETURN 0.
    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Send the response. The tests replace it.
    ------------------------------------------------------------------------------*/
    METHOD PROTECTED VOID SendJson
        ( INPUT oBody   AS JsonObject,
          INPUT eStatus AS StatusCodeEnum ):

        DEFINE VARIABLE oResponse AS IHttpResponse     NO-UNDO.
        DEFINE VARIABLE oWriter   AS WebResponseWriter NO-UNDO.
        DEFINE VARIABLE lcBody    AS LONGCHAR          NO-UNDO.

        oResponse = NEW WebResponse().
        oBody:Write(lcBody).

        ASSIGN
            oResponse:StatusCode    = INTEGER(eStatus)
            oResponse:ContentType   = "application/json":U
            oResponse:ContentLength = LENGTH(lcBody, "RAW":U)
            oResponse:Entity        = oBody.

        ASSIGN oWriter = NEW WebResponseWriter(oResponse).
        oWriter:Open().
        oWriter:Write(lcBody).
        oWriter:Close().

    END METHOD.

    /*------------------------------------------------------------------------------
      Purpose: Write a JSON error response: { "error": "<message>" }
    ------------------------------------------------------------------------------*/
    METHOD PRIVATE INTEGER WriteErrorResponse
        ( INPUT eStatus  AS StatusCodeEnum,
          INPUT cMessage AS CHARACTER ):

        DEFINE VARIABLE oBody AS JsonObject NO-UNDO.
        oBody = NEW JsonObject().
        oBody:Add("error", cMessage).
        RETURN THIS-OBJECT:WriteJsonResponse(oBody, eStatus).

    END METHOD.

END CLASS.
