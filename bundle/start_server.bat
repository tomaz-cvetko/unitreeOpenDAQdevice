@echo off
rem Starts the RobotDog openDAQ server. Keep this window open while measuring; press Enter in it to stop.
rem If the server stops with an error, this window stays open and shows the error and the exit code.
rem
rem Optional switches for finding startup problems (they can be combined):
rem   trace        write a CycloneDDS discovery trace to bin\cyclonedds-trace-<process id>.log
rem   notypeinfo   ignore the DDS type information the robot sends (match its data type by name only)
setlocal

rem Taken before the option loop: shift also shifts %0, so %~dp0 is wrong after it.
rem The full path matters: Windows can be set up to not run programs from the current folder.
set "BIN=%~dp0bin"
cd /d "%BIN%"

:next_arg
if "%~1"=="" goto :start
if /i "%~1"=="trace" (call :enable_trace) else if /i "%~1"=="notypeinfo" (call :ignore_type_info) else (echo Unknown option: %~1)
shift
goto :next_arg

:start
"%BIN%\server_example.exe"
set "EXIT_CODE=%errorlevel%"
set "EXIT_HEX=%=ExitCode%"
if "%EXIT_CODE%"=="0" goto :eof

echo.
echo server_example.exe stopped with exit code %EXIT_CODE% (0x%EXIT_HEX%).
echo   0x00000001: it could not start, see the ERROR line above.
echo   0xC0000005, 0xC0000409, 0xE06D7363: it crashed, see the FATAL line above.
echo Please send a screenshot of this window (and the cyclonedds-trace-*.log file from bin, if there is one).
pause
goto :eof

:enable_trace
set "CYCLONE_FRAGMENT=<CycloneDDS><Domain><Tracing><Category>fatal,error,warning,info,config,discovery,plist</Category><OutputFile>cyclonedds-trace-${CYCLONEDDS_PID}.log</OutputFile></Tracing></Domain></CycloneDDS>"
call :add_cyclone_config
echo CycloneDDS trace: %CD%\cyclonedds-trace-^<process id^>.log
exit /b

:ignore_type_info
rem 1.16 is the DDS vendor id of CycloneDDS, which the robot uses
set "CYCLONE_FRAGMENT=<CycloneDDS><Domain><Compatibility><IgnoreTypeInformation>1.16</IgnoreTypeInformation></Compatibility></Domain></CycloneDDS>"
call :add_cyclone_config
echo CycloneDDS: ignoring the type information sent by CycloneDDS peers (the robot)
exit /b

:add_cyclone_config
rem Appended, so a CYCLONEDDS_URI that is already set (e.g. the network adapter choice from README.md) still applies
if defined CYCLONEDDS_URI (set "CYCLONEDDS_URI=%CYCLONEDDS_URI%,%CYCLONE_FRAGMENT%") else (set "CYCLONEDDS_URI=%CYCLONE_FRAGMENT%")
exit /b
