@echo off
rem Starts TableScope. Startup parameters of OpenEdge can be added, for example to connect to a database:
rem   TableScope.bat -db sports2020 -ld sports2020 -H dbhost -S 20000
rem   TableScope.bat -pf C:\full\path\to\databases.pf

rem The OpenEdge that the app was built with. If it is not there, the variable DLC decides
if exist "@DLC@\bin\prowin.exe" set "DLC=@DLC@"
if not exist "%DLC%\bin\prowin.exe" (
  echo OpenEdge was not found. Set the variable DLC to its installation folder.
  pause
  exit /b 1
)
start "" /D "%~dp0app" "%DLC%\bin\prowin.exe" -p tablescope.p -cpinternal UTF-8 -cpstream UTF-8 %*
