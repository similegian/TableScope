/* Finds out where the data of a server comes from */

USING tablescope.*.

BLOCK-LEVEL ON ERROR UNDO, THROW.

CLASS tablescope.SourceFinder IMPLEMENTS ISourceFinder:

    DEFINE PRIVATE VARIABLE oServers AS Servers NO-UNDO.

    CONSTRUCTOR PUBLIC SourceFinder ( INPUT poServers AS Servers ):
        oServers = poServers.
    END CONSTRUCTOR.

    METHOD PUBLIC IDataSource FindSource ( INPUT pcServerId AS CHARACTER ):
        IF pcServerId EQ Servers:LocalId THEN
            RETURN NEW LocalSource().
        RETURN NEW ApiSource(oServers:GetBaseUrl(pcServerId)).
    END METHOD.

END CLASS.
