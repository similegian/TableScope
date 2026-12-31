/* Runs OpenEdge's ABLUnit with the files in -param, outside batch mode */

PROPATH = "test,build/rcode,src," + OS-GETENV("DLC") + "/gui/ablunit.pl," + PROPATH.
/* As the app does. Dynamic, because this is compiled before the path is set */
DYNAMIC-INVOKE("tablescope.ui.Announcer", "TurnOn").
RUN ABLUnitCore.p.
QUIT.
