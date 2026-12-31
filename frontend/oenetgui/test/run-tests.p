/* Runs OpenEdge's ABLUnit with the files in -param, outside batch mode */

PROPATH = "test,build/rcode,src," + OS-GETENV("DLC") + "/gui/ablunit.pl," + PROPATH.
RUN ABLUnitCore.p.
QUIT.
