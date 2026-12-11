@echo off
setlocal enabledelayedexpansion
set "scriptPath=%~f0"
:: Set UTF-8 encoding for better character support
chcp 65001 >nul

:: Add App execution aliases to PATH (ensures winget is found when running as Admin)
set "PATH=%PATH%;%LOCALAPPDATA%\Microsoft\WindowsApps;%USERPROFILE%\AppData\Local\Microsoft\WindowsApps"


:: =============================================================================
:: Script: winsyscli.bat
:: Description: Windows maintenance tool for system info, package management, and system repair.
:: Author: Helge Grindbakken
:: Version: 6.4.1
:: =============================================================================

:: Log file and environment defaults
if not defined SystemDrive set "SystemDrive=C:"
if not defined SystemRoot set "SystemRoot=C:\Windows"
set "logFile=%~dp0%COMPUTERNAME%_update_log.txt"
set "appVersion=6.4.1"
title WinSysCLI - Windows Package Updater and System Maintenance Tool v%appVersion%
set "includeUserScopeAdmin=0"
set "includeUnknownVer=0"
set "excludeSelfUpdating=1"
set "showSystemRuntimes=0"
set "sessUpdated=0"
set "sessInstalled=0"
set "sessUninstalled=0"
set "sessRepairs=0"
set "sessStartEpoch="
for /f "delims=" %%t in ('powershell -NoProfile -Command "[int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())" ^<nul') do set "sessStartEpoch=%%t"

:: Define ANSI Color Codes (Optimized 256-color palette for Windows Terminal)
for /f %%a in ('echo prompt $E^| cmd') do set "ESC=%%a"
set "RED=%ESC%[38;5;203m"
set "GREEN=%ESC%[38;5;114m"
set "YELLOW=%ESC%[38;5;215m"
set "BLUE=%ESC%[38;5;75m"
set "PURPLE=%ESC%[38;5;141m"
set "CYAN=%ESC%[38;5;117m"
set "GREY=%ESC%[38;5;246m"
set "DARKGREY=%ESC%[90m"
set "WHITE=%ESC%[38;5;231m"
set "RESET=%ESC%[0m"

:: Check for Admin Rights
fsutil dirty query %SystemDrive% >nul 2>&1
if %errorlevel% equ 0 (
    set "isAdmin=%GREEN%Yes%RESET%"
    set "isAdminRaw=Yes"
) else (
    set "isAdmin=%RED%No%RESET%"
    set "isAdminRaw=No"
)

:: Check for Winget
winget --version >nul 2>&1
if %errorlevel% neq 0 (
    cls
    echo %RED%Error: Winget is not installed or not found in PATH.%RESET%
    echo  Winget ^(Windows Package Manager^) is required for this tool to function.
    echo.
    echo  Would you like to attempt to install it now?
    echo.
    choice /c YN /n /m " Install Winget? [Y/N]: "
    if errorlevel 2 (
        echo.
        echo  %YELLOW%Winget is required. Exiting...%RESET%
        pause
        goto :exitScript
    )
    goto :installWinget
)

:gatherSystemInfo
:: Check for Internet Connection
ping -n 1 8.8.8.8 >nul 2>&1
if %errorlevel% equ 0 (
    set "isOnline=%GREEN%Online%RESET%"
) else (
    set "isOnline=%RED%Offline%RESET%"
)

:: Clear previous system info properties before gathering
for %%v in (OSCaption OSVersion OSBuild CPUName CPUCores CPUThreads GPUName GPUVRAM GPUDriver RAMAmount RAMType RAMRated RAMRunning RAMManufacturer RAMPartNumber MoboVendor MoboProduct BIOSVer DiskSpace Uptime RebootPending WingetDownloader NetworkIP Resolution ReBARStatus HDRStatus MouseAccelStatus TrueUser) do set "%%v="

:: Gather System Information (Optimized to an embedded PowerShell call with BOM-free UTF-8)
echo Gathering system information...
set "tempSysInfo=%temp%\sysinfo_%random%.txt"
set "tempSysErr=%temp%\sysinfo_err_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('sysinfo', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempSysInfo%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" 2> "%tempSysErr%" <nul
if exist "%tempSysErr%" (
    for /f %%i in ("%tempSysErr%") do if %%~zi gtr 0 (
        echo.
        echo  %RED%PowerShell Diagnostics Error:%RESET%
        type "%tempSysErr%"
        echo.
        pause
    )
    del "%tempSysErr%" >nul 2>&1
)
if exist "%tempSysInfo%" (
    for /f "usebackq tokens=1* delims==" %%a in ("%tempSysInfo%") do (
        set "%%a=%%b"
    )
    del "%tempSysInfo%" >nul 2>&1
)

:: Set default fallback values for all gathered properties
if not defined TrueUser set "TrueUser=%USERNAME%"
if not defined COMPUTERNAME set "COMPUTERNAME=Unknown"
if not defined NetworkIP set "NetworkIP=Offline"
if not defined DiskSpace set "DiskSpace=Unknown"
if not defined Uptime set "Uptime=Unknown"
if not defined GPUDriver set "GPUDriver=Unknown"
if not defined CPUCores set "CPUCores=Unknown"
if not defined CPUThreads set "CPUThreads=Unknown"
if not defined Resolution set "Resolution=Unknown"
if not defined RAMRunning set "RAMRunning=Unknown"
if not defined RAMRated set "RAMRated=Unknown"
if not defined RAMType set "RAMType=Unknown"
if not defined RAMManufacturer set "RAMManufacturer="
if not defined RAMPartNumber set "RAMPartNumber="
if not defined OSCaption set "OSCaption=Windows"
if not defined OSVersion set "OSVersion=Unknown"
if not defined OSBuild set "OSBuild=Unknown"
if not defined CPUName set "CPUName=Unknown"
if not defined GPUName set "GPUName=Unknown"
if not defined GPUVRAM set "GPUVRAM=Unknown"
if not defined MoboVendor set "MoboVendor=Unknown"
if not defined MoboProduct set "MoboProduct=Unknown"
if not defined BIOSVer set "BIOSVer=Unknown"
if not defined ReBARStatus set "ReBARStatus=Unknown"
if not defined HDRStatus set "HDRStatus=Unknown"
if not defined MouseAccelStatus set "MouseAccelStatus=Unknown"
if not defined RebootPending set "RebootPending=No"
if not defined WingetDownloader set "WingetDownloader=default"

set "WingetDownloadDisplay=%YELLOW%Standard [Slow]%RESET%"
if /i "!WingetDownloader!"=="wininet" set "WingetDownloadDisplay=%GREEN%WinINet [Fast]%RESET%"

set "RebootPendingDisplay="
if "!RebootPending!"=="Yes" set "RebootPendingDisplay= %YELLOW%[Reboot Pending]%RESET%"

set "MouseAccelDisplay=%WHITE%!MouseAccelStatus!%RESET%"
if "!MouseAccelStatus!"=="Enabled" set "MouseAccelDisplay=%RED%Enabled%RESET%"
if "!MouseAccelStatus!"=="Disabled" set "MouseAccelDisplay=%GREEN%Disabled%RESET%"

:: Check for Overclock
set "RAMRunningDisplay=%RAMRunning% MHz"
if "%RAMRunning%"=="Unknown" set "RAMRunningDisplay=Unknown"
if "%RAMRated%"=="Unknown" set "RAMRated=Unknown"
if not "%RAMRated%"=="Unknown" if not "%RAMRunning%"=="Unknown" (
    if !RAMRunning! gtr !RAMRated! (
        set "RAMRunningDisplay=!RAMRunning! MHz [OC]"
    )
)

set "RAMTypeDisplay="
if not "%RAMType%"=="Unknown" set "RAMTypeDisplay= %RAMType%"

set "RAMModuleDisplay="
if defined RAMManufacturer if not "!RAMManufacturer!"=="" if not "!RAMManufacturer!"=="Unknown" (
    set "RAMModuleDisplay= !RAMManufacturer!"
)
if defined RAMPartNumber if not "!RAMPartNumber!"=="" if not "!RAMPartNumber!"=="Unknown" (
    if defined RAMModuleDisplay (
        set "RAMModuleDisplay=!RAMModuleDisplay! !RAMPartNumber!"
    ) else (
        set "RAMModuleDisplay= !RAMPartNumber!"
    )
)

:mainMenu
cls
title WinSysCLI - Windows Package Updater and System Maintenance Tool v%appVersion%
set "hostPad=%COMPUTERNAME%                        "
set "hostCol=!hostPad:~0,24!"
if "!isAdminRaw!"=="Yes" (
    set "adminCol=%isAdmin%                     "
) else (
    set "adminCol=%isAdmin%                      "
)
set "ipCol=%NetworkIP%"
if "!ipCol:~23,1!"=="" (
    set "ipPad=%NetworkIP%                        "
    set "ipCol=!ipPad:~0,24!"
)

echo %BLUE%================================================================================%RESET%
echo   %PURPLE%WinSysCLI - WINDOWS PACKAGE UPDATER AND SYSTEM MAINTENANCE TOOL v%appVersion%%RESET%
echo %BLUE%--- %CYAN%::: STATUS AND METADATA :::%BLUE% ------------------------------------------------%RESET%
echo   %GREY%Host Name       :%RESET% %WHITE%!hostCol!%RESET%  %GREY%Active User         :%RESET% %WHITE%!TrueUser!%RESET%
echo   %GREY%Administrator   :%RESET% !adminCol!  %GREY%Internet Connection :%RESET% %isOnline%
echo   %GREY%Network IP      :%RESET% %WHITE%!ipCol!%RESET%  %GREY%Winget Download     :%RESET% !WingetDownloadDisplay!
echo %BLUE%--- %CYAN%::: SYSTEM SPECIFICATIONS :::%BLUE% ----------------------------------------------%RESET%
echo   %GREY%Operating System :%RESET% %WHITE%%OSCaption% (%OSVersion%, Build %OSBuild%)%RESET%!RebootPendingDisplay!
echo   %GREY%Processor        :%RESET% %WHITE%%CPUName% (%CPUCores% Cores / %CPUThreads% Threads)%RESET%
echo   %GREY%Memory (RAM)     :%RESET% %WHITE%%RAMAmount%%RAMTypeDisplay%!RAMModuleDisplay!%RESET% (%GREY%Rated:%RESET% %WHITE%%RAMRated% MHz%RESET% %GREY%^| Running:%RESET% %WHITE%!RAMRunningDisplay!)%RESET%
echo   %GREY%Graphics Card    :%RESET% %WHITE%%GPUName% (%GPUVRAM%)%RESET% %GREY%^| ReBAR:%RESET% %WHITE%!ReBARStatus!%RESET%
echo   %GREY%Graphics Driver  :%RESET% %WHITE%%GPUDriver%%RESET%
echo   %GREY%Motherboard      :%RESET% %WHITE%%MoboVendor% %MoboProduct% (%GREY%BIOS:%RESET% %WHITE%%BIOSVer%)%RESET%
echo   %GREY%System Disk (%SystemDrive%) :%RESET% %WHITE%%DiskSpace%%RESET%
echo   %GREY%Display Output   :%RESET% %WHITE%%Resolution%%RESET% %GREY%^| HDR:%RESET% %WHITE%!HDRStatus!%RESET% %GREY%^| Mouse Accel:%RESET% !MouseAccelDisplay!
echo %BLUE%--- %CYAN%::: ACTIONABLE UTILITIES :::%BLUE% -----------------------------------------------%RESET%
echo   %PURPLE%[1]%RESET% %WHITE%Query Installed Software Inventory%RESET%   %PURPLE%[4]%RESET% %WHITE%Open Windows Update ^(Windows Settings^)%RESET%
echo   %PURPLE%[2]%RESET% %WHITE%Manage Available Software Updates%RESET%    %PURPLE%[5]%RESET% %RED%System Integrity and Repair Tools%RESET%
echo   %PURPLE%[3]%RESET% %WHITE%Search and Install Software%RESET%          %PURPLE%[L]%RESET% %WHITE%WinSysCLI Logs and Export Tools%RESET%
if "!isAdminRaw!"=="No" (
    echo   %PURPLE%[E]%RESET% %YELLOW%Relaunch as Administrator ^(UAC^)%RESET%      %PURPLE%[R]%RESET% %WHITE%Refresh Info%RESET%   %PURPLE%[0]%RESET% %WHITE%Exit ^([ENTER]^)%RESET%
) else (
    echo   %PURPLE%[R]%RESET% %WHITE%Refresh System Info and Status%RESET%       %PURPLE%[0]%RESET% %WHITE%Exit Application ^([ENTER]^)%RESET%
)
echo %BLUE%================================================================================%RESET%

set "choice="
set /p "choice= Selection: "
if not defined choice goto :confirmExit
if "!choice!"=="0" goto :exitScript
if "!choice!"=="6" goto :exitScript
if /i "!choice!"=="R" goto :gatherSystemInfo
if /i "!choice!"=="E" goto :relaunchAdmin
if /i "!choice!"=="L" goto :maintenanceMenu
if "!choice!"=="5" goto :systemRepairMenu
if "!choice!"=="4" goto :windowsUpdateFlow
if "!choice!"=="3" goto :searchSoftwareMenu
if "!choice!"=="2" goto :listOutdated
if "!choice!"=="1" goto :listInstalledMenu
goto :mainMenu

:relaunchAdmin
if "!isAdminRaw!"=="Yes" goto :mainMenu
echo.
echo  %YELLOW%Requesting Administrator elevation ^(UAC^)...%RESET%
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath 'cmd.exe' -ArgumentList '/c \"\"%~f0\"\"' -Verb RunAs" <nul >nul 2>&1
if !errorlevel! equ 0 goto :exitScript
echo  %RED%Elevation was cancelled or failed. Returning to menu...%RESET%
pause
goto :mainMenu

:confirmExit
cls
title WinSysCLI - Windows Package Updater and System Maintenance Tool v%appVersion% - Exit Confirmation
set "rebootSummary=%GREEN%No%RESET%"
if /i "!RebootPending!"=="Yes" set "rebootSummary=%YELLOW%Yes [Restart Recommended]%RESET%"
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%WinSysCLI - WINDOWS PACKAGE UPDATER AND SYSTEM MAINTENANCE TOOL v%appVersion%%RESET%
echo %BLUE%--- %CYAN%::: SESSION SUMMARY :::%BLUE% ----------------------------------------------------%RESET%
echo.
echo   %GREY%Packages       :%RESET% %GREEN%!sessUpdated! Updated%RESET%  %GREY%^|%RESET%  %CYAN%!sessInstalled! Installed%RESET%  %GREY%^|%RESET%  %RED%!sessUninstalled! Uninstalled%RESET%
echo   %GREY%Repair Actions :%RESET% %WHITE%!sessRepairs! Executed%RESET%
echo   %GREY%Reboot Pending :%RESET% !rebootSummary!
echo.
echo %BLUE%--- %CYAN%::: EXIT CONFIRMATION :::%BLUE% --------------------------------------------------%RESET%
echo.
echo   %YELLOW%Are you sure you want to close this maintenance session?%RESET%
echo.
echo   %PURPLE%[Y / ENTER]%RESET% %WHITE%Confirm and Exit%RESET%    %GREY%^|%RESET%    %PURPLE%[N]%RESET% %WHITE%Return to Main Menu%RESET%
echo.
echo %BLUE%================================================================================%RESET%
echo.
set "exitConfirm="
set /p "exitConfirm= Selection: "
if not defined exitConfirm goto :exitScript
set "exitConfirm=!exitConfirm: =!"
if "!exitConfirm!"=="" goto :exitScript
if /i "!exitConfirm!"=="Y" goto :exitScript
if /i "!exitConfirm!"=="YES" goto :exitScript
if /i "!exitConfirm!"=="N" goto :mainMenu
if /i "!exitConfirm!"=="NO" goto :mainMenu
goto :confirmExit

:exitScript
cls
echo %BLUE%================================================================================%RESET%
echo   %CYAN%+--------------------------------------------------------------------------+%RESET%
echo   %CYAN%^|%RESET%  %PURPLE%WinSysCLI - WINDOWS PACKAGE UPDATER AND SYSTEM MAINTENANCE TOOL%RESET%   %CYAN%v%appVersion%%RESET%  %CYAN%^|%RESET%
echo   %CYAN%^|%RESET%  %GREY%Session Termination and Workspace Cleanup%RESET%                               %CYAN%^|%RESET%
echo   %CYAN%+--------------------------------------------------------------------------+%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %CYAN%[*]%RESET% %WHITE%Releasing background handles and temporary files...%RESET%
taskkill /f /fi "WINDOWTITLE eq Installed Software" >nul 2>&1
if defined tempInstalled del "%tempInstalled%" >nul 2>&1
if defined tempSearch del "%tempSearch%" >nul 2>&1
if defined tempDlStatus del "%tempDlStatus%" >nul 2>&1
if defined tempOutdated del "%tempOutdated%" >nul 2>&1
if defined tempWuInfo del "%tempWuInfo%" >nul 2>&1
if defined tempSysInfo del "%tempSysInfo%" >nul 2>&1
if defined tempSysErr del "%tempSysErr%" >nul 2>&1
if defined tempStore del "%tempStore%" >nul 2>&1
if defined tempPins del "%tempPins%" >nul 2>&1
if defined tempMsiDiag del "%tempMsiDiag%" >nul 2>&1
if defined tempNetStatus del "%tempNetStatus%" >nul 2>&1
powershell -NoProfile -Command "Start-Sleep -Milliseconds 180" <nul >nul 2>&1
echo   %GREEN%[OK]%RESET% %GREY%Temporary workspace artifacts cleared.%RESET%
echo   %CYAN%[*]%RESET% %WHITE%Resetting console title and session state...%RESET%
title Command Prompt
powershell -NoProfile -Command "Start-Sleep -Milliseconds 180" <nul >nul 2>&1
echo   %GREEN%[OK]%RESET% %WHITE%Session closed at %date% %time% for user %CYAN%!TrueUser!%WHITE%. Goodbye.%RESET%
echo %RESET%
powershell -NoProfile -Command "Start-Sleep -Milliseconds 220" <nul >nul 2>&1
goto :eof

:listInstalledMenu
if defined tempInstalled del "%tempInstalled%" >nul 2>&1
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%QUERY INSTALLED SOFTWARE INVENTORY%RESET%
echo %BLUE%================================================================================%RESET%
if "!showSystemRuntimes!"=="1" (
    echo   %GREY%Runtime Filter :%RESET% %YELLOW%Showing ALL packages ^(including Windows runtimes and MSIX^)%RESET%
) else (
    echo   %GREY%Runtime Filter :%RESET% %GREEN%Active ^(hiding internal Windows runtimes and MSIX duplicates^)%RESET%
)
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo   You can search/filter your installed software by name, Package ID, or publisher.
echo.
echo   %CYAN%::: SEARCH GUIDELINES AND WILDCARDS :::%RESET%
echo   %PURPLE%-%RESET% Substring search is fully supported ^(e.g. "note" matches "Notepad"^).
echo   %PURPLE%-%RESET% Use %WHITE%*%RESET% as a wildcard for zero or more characters ^(e.g. %WHITE%note*++%RESET%^).
echo   %PURPLE%-%RESET% Use %WHITE%?%RESET% as a wildcard for a single character ^(e.g. %WHITE%note?ad%RESET%^).
echo   %PURPLE%-%RESET% Allowed characters: letters, numbers, spaces, and %WHITE%._-:+*?%RESET%
echo.
echo   %CYAN%::: QUICK NAVIGATION AND ACTIONS :::%RESET%
echo   %PURPLE%[A]%RESET% %WHITE%List Installed Software ^(or enter %WHITE%*%WHITE%^)%RESET%
echo   %PURPLE%[F]%RESET% %WHITE%Toggle System Runtimes / MSIX Frameworks Display%RESET%
echo   %PURPLE%[G]%RESET% %WHITE%Launch Interactive Grid Window ^(Out-GridView^)%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Main Menu ^(or press [ENTER] on empty field^)%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
set "filterQuery="
set /p "filterQuery= Enter filter query (A to list all, F to toggle runtimes, G for Grid, [0/ENTER] to return): "
if not defined filterQuery goto :mainMenu
set "testFilter=!filterQuery: =!"
if "!testFilter!"=="" goto :mainMenu
if "!testFilter!"=="0" goto :mainMenu
if /i "!filterQuery!"=="G" goto :listInstalledGrid
if /i "!testFilter!"=="G" goto :listInstalledGrid
if /i "!testFilter!"=="F" (
    if "!showSystemRuntimes!"=="1" (
        set "showSystemRuntimes=0"
set "sessUpdated=0"
set "sessInstalled=0"
set "sessUninstalled=0"
set "sessRepairs=0"
set "sessStartEpoch="
for /f "delims=" %%t in ('powershell -NoProfile -Command "[int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())" ^<nul') do set "sessStartEpoch=%%t"
    ) else (
        set "showSystemRuntimes=1"
    )
    goto :listInstalledMenu
)
if /i "!testFilter!"=="A" set "filterQuery="
if /i "!testFilter!"=="ALL" set "filterQuery="
if "!testFilter!"=="*" set "filterQuery="

:runInstalledQuery
cls
echo %BLUE%================================================================================%RESET%
if defined filterQuery (
    echo   %WHITE%FILTERING INSTALLED SOFTWARE FOR: !filterQuery!%RESET%
) else (
    echo   %WHITE%LISTING INSTALLED SOFTWARE%RESET%
)
echo %BLUE%================================================================================%RESET%
echo.
echo  Querying installed software list, please wait...
echo.

:: Clear variables
for /f "tokens=1 delims==" %%a in ('set installedPkg 2^>nul') do set "%%a="
set "installedCount=0"
set "tempInstalled=%temp%\installed_%random%.txt"

:: Run PowerShell installed-list query
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('installed-list', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempInstalled%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul

:parseInstalledResults
set "firstLine="
if exist "%tempInstalled%" set /p "firstLine=" < "%tempInstalled%"
if "!firstLine:~0,6!"=="ERROR:" (
    echo.
    echo  %RED%Error querying installed software inventory:%RESET%
    echo  !firstLine:~6!
    echo.
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    pause
    goto :listInstalledMenu
)

for /f "tokens=1 delims==" %%a in ('set installedPkgName 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set installedPkgId 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set installedPkgVer 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set installedPkgSource 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set installedPkgPublisher 2^>nul') do set "%%a="
set "installedCount=0"

for /f "usebackq tokens=1,2,3,4,5 delims=|" %%a in ("%tempInstalled%") do (
    set /a installedCount+=1
    set "installedPkgName[!installedCount!]=%%a"
    set "installedPkgId[!installedCount!]=%%b"
    set "installedPkgVer[!installedCount!]=%%c"
    set "installedPkgSource[!installedCount!]=%%d"
    set "installedPkgPublisher[!installedCount!]=%%e"
)

if !installedCount! equ 0 (
    echo  %RED%No installed packages found matching "!filterQuery!".%RESET%
    echo.
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    pause
    goto :listInstalledMenu
)

:displayInstalledResults
cls
echo %BLUE%=====================================================================================================%RESET%
if defined filterQuery (
    echo   %WHITE%INSTALLED SOFTWARE MATCHING: !filterQuery! ^(!installedCount! packages^)%RESET%
) else (
    echo   %WHITE%INSTALLED SOFTWARE INVENTORY ^(!installedCount! packages^)%RESET%
)
if "!showSystemRuntimes!"=="1" (
    echo   %YELLOW%[VIEW] Showing ALL packages including Windows system runtimes and MSIX ^(Press [F] to filter^)%RESET%
) else (
    echo   %CYAN%[VIEW] System runtimes and duplicate MSIX wrappers are hidden ^(Press [F] to show all^)%RESET%
)
echo %BLUE%=====================================================================================================%RESET%
echo.
echo   [#]   Application Name                      Package ID                          Version        Source
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
for /l %%i in (1, 1, !installedCount!) do (
    set "idxPad=  "
    if %%i lss 10 set "idxPad=   "
    if %%i geq 100 set "idxPad= "
    set "dispName=!installedPkgName[%%i]!                                    "
    set "dispName=!dispName:~0,36!"
    set "dispPub=!installedPkgPublisher[%%i]!                                  "
    set "dispPub=!dispPub:~0,34!"
    if "!installedPkgPublisher[%%i]!"=="(Local / Registry)" set "dispPub=%DARKGREY%!dispPub!%RESET%"
    if "!installedPkgPublisher[%%i]!"=="(Local / MSIX)" set "dispPub=%DARKGREY%!dispPub!%RESET%"
    set "dispVer=!installedPkgVer[%%i]!             "
    set "dispVer=!dispVer:~0,13!"
    if /i "!installedPkgVer[%%i]!"=="Unknown" set "dispVer=%DARKGREY%!dispVer!%RESET%"
    set "dispSrc=!installedPkgSource[%%i]!       "
    set "dispSrc=!dispSrc:~0,7!"
    if /i "!installedPkgSource[%%i]!"=="Local" set "dispSrc=%DARKGREY%!dispSrc!%RESET%"
    if /i "!installedPkgSource[%%i]!"=="Unknown" set "dispSrc=%DARKGREY%!dispSrc!%RESET%"
    echo   [%CYAN%%%i%RESET%]!idxPad!!dispName!  !dispPub!  !dispVer!  !dispSrc!
)
if !installedCount! gtr 25 (
    echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
    echo   [#]   Application Name                      Package ID                          Version        Source
)
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
echo %BLUE%--- %CYAN%::: ACTIONS, SORTING AND NAVIGATION :::%BLUE% ---------------------------------------------------------%RESET%
echo   %PURPLE%[F]%RESET% %WHITE%Toggle Runtimes%RESET%  %GREY%^|%RESET%  %PURPLE%[N]%RESET% %WHITE%Sort Name ^(A-Z^)%RESET%  %GREY%^|%RESET%  %PURPLE%[G]%RESET% %WHITE%Grid View ^(Out-GridView^)%RESET%
echo %DARKGREY%-----------------------------------------------------------------------------------------------------%RESET%
echo   %PURPLE%[Number / s:Number]%RESET% %WHITE%App Info and Package ID%RESET%    %PURPLE%[c:Number]%RESET%  %WHITE%Copy Package ID to Clipboard%RESET%
echo   %PURPLE%[u:Number]%RESET%    %RED%Uninstall%RESET% %WHITE%^(e.g. u:1, u:1,2^)%RESET%      %PURPLE%[0 / ENTER]%RESET% %WHITE%Return to Query Menu%RESET%
echo %BLUE%=====================================================================================================%RESET%
echo.
set "uninstallChoice="
set /p "uninstallChoice= Selection: "
if not defined uninstallChoice (
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    goto :listInstalledMenu
)

set "cleanChoice=!uninstallChoice: =!"
if "!cleanChoice!"=="" (
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    goto :listInstalledMenu
)
if "!cleanChoice!"=="0" (
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    goto :listInstalledMenu
)

if /i "!cleanChoice!"=="G" (
    goto :listInstalledGrid
)

if /i "!cleanChoice!"=="F" (
    if "!showSystemRuntimes!"=="1" (
        set "showSystemRuntimes=0"
set "sessUpdated=0"
set "sessInstalled=0"
set "sessUninstalled=0"
set "sessRepairs=0"
set "sessStartEpoch="
for /f "delims=" %%t in ('powershell -NoProfile -Command "[int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds())" ^<nul') do set "sessStartEpoch=%%t"
    ) else (
        set "showSystemRuntimes=1"
    )
    if defined tempInstalled del "%tempInstalled%" >nul 2>&1
    goto :runInstalledQuery
)

if /i "!cleanChoice!"=="N" (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$lines = [System.IO.File]::ReadAllLines(\"%tempInstalled%\", [System.Text.UTF8Encoding]::new($false)); $sorted = $lines | ForEach-Object { $p = $_ -split '\|'; [PSCustomObject]@{Line=$_; Name=$p[0]} } | Sort-Object Name; [System.IO.File]::WriteAllLines(\"%tempInstalled%\", [string[]]($sorted.Line), [System.Text.UTF8Encoding]::new($false))" <nul
    goto :parseInstalledResults
)

:: Check for Copy Package ID prefix (e.g. c1, C1, c:1)
set "firstChar=!cleanChoice:~0,1!"
set "restCopy=!cleanChoice:~1!"
if /i "!firstChar!"=="c" if defined restCopy (
    if "!restCopy:~0,1!"==":" set "restCopy=!restCopy:~1!"
    if not defined installedPkgId[!restCopy!] (
        echo  %RED%Invalid package number: !restCopy!%RESET%
        pause
        goto :displayInstalledResults
    )
    for %%i in (!restCopy!) do (
        set "copyTargetId=!installedPkgId[%%i]!"
        set "copyTargetName=!installedPkgName[%%i]!"
    )
    goto :copyInstalledPackageId
)

:: Parse prefix and index
set "isUninstall=0"
if /i "!firstChar!"=="u" (
    set "isUninstall=1"
    set "secondChar=!cleanChoice:~1,1!"
    if "!secondChar!"==":" (
        set "selectionList=!cleanChoice:~2!"
    ) else (
        set "selectionList=!cleanChoice:~1!"
    )
) else (
    set "isUninstall=0"
    set "selectionList=!cleanChoice!"
    if "!firstChar!"=="?" (
        set "selectionList=!cleanChoice:~1!"
    )
    if /i "!firstChar!"=="s" (
        set "selectionList=!cleanChoice:~1!"
        if "!selectionList:~0,1!"==":" set "selectionList=!selectionList:~1!"
    )
)

:: Clear previous uninstaller references
for /f "tokens=1 delims==" %%a in ('set uninstallPkg 2^>nul') do set "%%a="
set "selectedCount=0"

if "!isUninstall!"=="1" (
    set "cleanList=!selectionList:,= !"
    for %%a in (!cleanList!) do (
        set "idx=%%a"
        if defined installedPkgId[!idx!] (
            set /a selectedCount+=1
            for %%n in (!selectedCount!) do (
                set "uninstallPkgId[%%n]=!installedPkgId[%%a]!"
                set "uninstallPkgName[%%n]=!installedPkgName[%%a]!"
            )
        )
    )
    if !selectedCount! equ 0 (
        echo  %RED%No valid packages selected.%RESET%
        pause
        goto :displayInstalledResults
    )
    goto :startUninstallation
) else (
    if not defined installedPkgId[!selectionList!] (
        echo  %RED%Invalid selection.%RESET%
        pause
        goto :displayInstalledResults
    )
    set "targetId=!installedPkgId[%selectionList%]!"
    set "targetName=!installedPkgName[%selectionList%]!"
    set "targetVer=!installedPkgVer[%selectionList%]!"
    set "targetSrc=!installedPkgSource[%selectionList%]!"
    goto :showInstalledPackageDetails
)

:copyInstalledPackageId
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-Clipboard -Value $env:copyTargetId" <nul >nul 2>&1
echo.
echo  %GREEN%Copied Package ID to Clipboard:%RESET% %CYAN%!copyTargetId!%RESET% ^(%WHITE%!copyTargetName!%RESET%^)
ping -n 3 127.0.0.1 >nul
goto :displayInstalledResults

:showInstalledPackageDetails
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%DETAILED INFORMATION: !targetName!%RESET%
echo %BLUE%================================================================================%RESET%
echo   %GREY%Application Name :%RESET% %WHITE%!targetName!%RESET%
echo   %GREY%Package ID       :%RESET% %CYAN%!targetId!%RESET%
echo   %GREY%Installed Ver    :%RESET% %WHITE%!targetVer!%RESET%
echo   %GREY%Package Source   :%RESET% %WHITE%!targetSrc!%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
set "isStoreInstall=0"
set "testId=!targetId:~0,6!"
if "!testId!"=="store:" (
    set "isStoreInstall=1"
    set "storeInstallName=!targetId:~6!"
)

if "!isStoreInstall!"=="1" (
    echo   Fetching details from Store CLI, please wait...
    echo.
    call store show "!storeInstallName!" < NUL
) else if /i "!targetSrc!"=="Local" (
    echo   %YELLOW%[NOTE] This application is registered locally in Windows without a Winget repository manifest.%RESET%
    echo.
    call winget list --id "!targetId!" --accept-source-agreements < NUL
) else (
    echo   Fetching manifest details from Winget, please wait...
    echo.
    call winget show --id "!targetId!" --accept-source-agreements < NUL
)
echo.
echo %BLUE%================================================================================%RESET%
echo  %CYAN%Press [C] to copy Package ID to Clipboard, or [R / ENTER] to return...%RESET%
choice /c CR /n /m " Selection [C to Copy ID / R to Return]: "
if !errorlevel! equ 1 (
    set "copyTargetId=!targetId!"
    set "copyTargetName=!targetName!"
    goto :copyInstalledPackageId
)
goto :displayInstalledResults

:startUninstallation
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%UNINSTALLING SOFTWARE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo  Ready to uninstall !selectedCount! package^(s^):
for /l %%i in (1, 1, !selectedCount!) do (
    echo   %CYAN%-%RESET% !uninstallPkgName[%%i]! [!uninstallPkgId[%%i]!]
)
echo.
choice /c YN /n /m " Proceed with uninstallation? [Y/N]: "
if errorlevel 2 goto :displayInstalledResults

echo.
for /l %%i in (1, 1, !selectedCount!) do (
    set "targetId=!uninstallPkgId[%%i]!"
    set "targetName=!uninstallPkgName[%%i]!"
    
    echo  Uninstalling !targetName! ...
    echo.
    echo %date% %time%: Uninstalling package !targetName! ^(!targetId!^) >> "%logFile%"
    
    set "isStoreInstall=0"
    set "testId=!targetId:~0,6!"
    if "!testId!"=="store:" (
        set "isStoreInstall=1"
        set "storeInstallName=!targetId:~6!"
    )
    
    if exist "%temp%\winget_uninstall.log" (
        del /f /q "%temp%\winget_uninstall.log" >nul 2>&1
        if exist "%temp%\winget_uninstall.log" rmdir /s /q "%temp%\winget_uninstall.log" >nul 2>&1
    )
    if "!isStoreInstall!"=="1" (
        call winget uninstall --id "!storeInstallName!" --accept-source-agreements --log "%temp%\winget_uninstall.log"
        set "uninstallErr=!errorlevel!"
    ) else (
        call winget uninstall --id "!targetId!" --accept-source-agreements --log "%temp%\winget_uninstall.log"
        set "uninstallErr=!errorlevel!"
    )
    
    if !uninstallErr! neq 0 (
        if exist "%temp%\winget_uninstall.log" if not exist "%temp%\winget_uninstall.log\*" (
            type "%temp%\winget_uninstall.log" 2>nul
            echo.
            findstr /i "user scope" "%temp%\winget_uninstall.log" >nul 2>&1
        ) else (
            cmd /c "exit /b 1"
        )
        if !errorlevel! equ 0 (
            echo  %YELLOW%================================================================================%RESET%
            echo  %YELLOW%[TIP] USER-SCOPED PACKAGE DETECTED%RESET%
            echo   This application was installed for the current user only - User Scope.
            echo   Because this script is running elevated as Administrator, Winget
            echo   prevents uninstalling user-scoped packages to protect user context.
            echo.
            echo   %CYAN%Workaround:%RESET%
            echo   1. Close this Administrator command window.
            echo   2. Double-click the batch file to run it normally [do NOT run as Admin].
            echo   3. Select option 1 and uninstall "!targetName!".
            echo  %YELLOW%================================================================================%RESET%
            echo.
        )
        echo  %RED%Error: Uninstallation of "!targetName!" failed with exit code !uninstallErr!.%RESET%
        echo %date% %time%: Uninstallation of !targetId! failed with exit code !uninstallErr!. >> "%logFile%"
    ) else (
        echo.
        echo  %GREEN%Uninstallation of "!targetName!" completed successfully!%RESET%
        set /a sessUninstalled+=1
        echo %date% %time%: Uninstallation of !targetId! completed successfully. >> "%logFile%"
    )
    if exist "%temp%\winget_uninstall.log" (
        del /f /q "%temp%\winget_uninstall.log" >nul 2>&1
        if exist "%temp%\winget_uninstall.log" rmdir /s /q "%temp%\winget_uninstall.log" >nul 2>&1
    )
    echo.
)
pause
if defined tempInstalled del "%tempInstalled%" >nul 2>&1
goto :listInstalledMenu

:listInstalledGrid
echo %date% %time%: Listing installed software (Grid View) >> "%logFile%"
echo.
echo  %YELLOW%[INFO] Launching the Interactive Grid Window in a separate process...%RESET%
echo  %GREY%The Grid window will open shortly on your screen.%RESET%
echo  %GREY%You can use it to sort, search, and filter your installed software.%RESET%
echo  %GREY%You may return to using this menu immediately.%RESET%
echo.
start "" /min powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('installed-grid', $null, $null)"
ping -n 4 127.0.0.1 >nul
goto :listInstalledMenu


:searchSoftwareMenu
if defined tempSearch del "%tempSearch%" >nul 2>&1
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%SEARCH AND INSTALL SOFTWARE%RESET%
echo %BLUE%================================================================================%RESET%
echo   %GREY%Active User                         :%RESET% %WHITE%!TrueUser!%RESET%
echo   %GREY%Administrator                       :%RESET% %isAdmin%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo   You can search for software by application name, ID, or publisher.
echo.
echo   %CYAN%::: SEARCH EXAMPLES :::%RESET%
echo   %PURPLE%-%RESET% By Name:      %WHITE%notepad++%RESET% or %WHITE%spotify%RESET%
echo   %PURPLE%-%RESET% By App ID:    %WHITE%Google.Chrome%RESET%
echo   %PURPLE%-%RESET% By Publisher: %WHITE%pub:Nvidia%RESET% or %WHITE%pub:Artcraft%RESET%
echo   %GREY%(Use the "pub:" prefix to search specifically by publisher name)%RESET%
echo.
echo   %CYAN%::: SEARCH GUIDELINES AND WILDCARDS :::%RESET%
echo   %PURPLE%-%RESET% Substring search is fully supported ^(e.g. searching "note" matches "Notepad"^).
echo   %PURPLE%-%RESET% Use %WHITE%*%RESET% as a wildcard for zero or more characters ^(e.g. %WHITE%note*++%RESET%^).
echo   %PURPLE%-%RESET% Use %WHITE%?%RESET% as a wildcard for a single character ^(e.g. %WHITE%note?ad%RESET%^).
echo   %PURPLE%-%RESET% Allowed characters: letters, numbers, spaces, and %WHITE%._-:+*?%RESET%
echo   %GREY%(Any other special characters will be automatically stripped for security)%RESET%
echo.
echo   %CYAN%::: QUICK NAVIGATION :::%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Main Menu ^(or press [ENTER] on empty field^)%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
set "searchQuery="
set /p "searchQuery= Enter search query (or press [0 / ENTER] to return): "
if not defined searchQuery goto :mainMenu

set "testQuery=!searchQuery: =!"
if "!testQuery!"=="" goto :mainMenu
if "!testQuery!"=="0" goto :mainMenu

set "isPubSearch=0"
set "testPub=!searchQuery:~0,4!"
if /i "!testPub!"=="pub:" (
    set "isPubSearch=1"
    set "searchQuery=!searchQuery:~4!"
)

cls
echo %BLUE%================================================================================%RESET%
if "!isPubSearch!"=="1" (
    echo   %WHITE%SEARCHING FOR PUBLISHER: !searchQuery!%RESET%
) else (
    echo   %WHITE%SEARCHING FOR: !searchQuery!%RESET%
)
echo %BLUE%================================================================================%RESET%
echo.
echo  Searching package sources, please wait...
echo.

:: Clear variables
for /f "tokens=1 delims==" %%a in ('set searchPkg 2^>nul') do set "%%a="
set "searchCount=0"
set "tempSearch=%temp%\search_%random%.txt"

:: Run PowerShell search (passing searchQuery via environment to prevent code injection)
if "!isPubSearch!"=="1" (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('search', $env:searchQuery, 'true'); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempSearch%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul
) else (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('search', $env:searchQuery, 'false'); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempSearch%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul
)

:parseSearchResults
set "firstLine="
if exist "%tempSearch%" set /p "firstLine=" < "%tempSearch%"
if "!firstLine:~0,6!"=="ERROR:" (
    echo.
    echo  %RED%Error searching packages:%RESET%
    echo  !firstLine:~6!
    echo.
    if defined tempSearch del "%tempSearch%" >nul 2>&1
    pause
    goto :searchSoftwareMenu
)

for /f "tokens=1 delims==" %%a in ('set searchPkgName 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set searchPkgId 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set searchPkgVer 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set searchPkgSource 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set searchPkgPublisher 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set searchPkgDate 2^>nul') do set "%%a="
set "searchCount=0"

for /f "usebackq tokens=1,2,3,4,5,6 delims=|" %%a in ("%tempSearch%") do (
    set /a searchCount+=1
    set "searchPkgName[!searchCount!]=%%a"
    set "searchPkgId[!searchCount!]=%%b"
    set "searchPkgVer[!searchCount!]=%%c"
    set "searchPkgSource[!searchCount!]=%%d"
    set "searchPkgPublisher[!searchCount!]=%%e"
    set "searchPkgDate[!searchCount!]=%%f"
)

if !searchCount! equ 0 (
    echo  %RED%No packages found matching "!searchQuery!".%RESET%
    echo.
    if defined tempSearch del "%tempSearch%" >nul 2>&1
    pause
    goto :searchSoftwareMenu
)

:displaySearchResults
cls
echo %BLUE%=====================================================================================================%RESET%
echo   %WHITE%SEARCH RESULTS FOR: !searchQuery! ^(!searchCount! packages^)%RESET%
echo %BLUE%=====================================================================================================%RESET%
echo.
echo   [#]   Package Name                                Publisher               Version       Released     Source
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
for /l %%i in (1, 1, !searchCount!) do (
    set "idxPad=  "
    if %%i lss 10 set "idxPad=   "
    if %%i geq 100 set "idxPad= "
    set "dispName=!searchPkgName[%%i]!                                        "
    set "dispName=!dispName:~0,40!"
    set "dispPub=!searchPkgPublisher[%%i]!                      "
    set "dispPub=!dispPub:~0,22!"
    if /i "!searchPkgPublisher[%%i]!"=="Unknown" set "dispPub=%DARKGREY%!dispPub!%RESET%"
    set "dispVer=!searchPkgVer[%%i]!            "
    set "dispVer=!dispVer:~0,12!"
    if /i "!searchPkgVer[%%i]!"=="Unknown" set "dispVer=%DARKGREY%!dispVer!%RESET%"
    set "dispDate=!searchPkgDate[%%i]!           "
    set "dispDate=!dispDate:~0,11!"
    if /i "!searchPkgDate[%%i]!"=="Unknown" set "dispDate=%DARKGREY%!dispDate!%RESET%"
    set "dispSrc=!searchPkgSource[%%i]!        "
    set "dispSrc=!dispSrc:~0,8!"
    if /i "!searchPkgSource[%%i]!"=="Unknown" set "dispSrc=%DARKGREY%!dispSrc!%RESET%"
    echo   [%CYAN%%%i%RESET%]!idxPad!!dispName!  !dispPub!  !dispVer!  !dispDate!  !dispSrc!
)
if !searchCount! gtr 25 (
    echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
    echo   [#]   Package Name                                Publisher               Version       Released     Source
)
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
echo %BLUE%--- %CYAN%::: ACTIONS, SORTING AND NAVIGATION :::%BLUE% ---------------------------------------------------------%RESET%
echo   %PURPLE%[N]%RESET% %WHITE%Sort by Name ^(A-Z^)%RESET%  %GREY%^|%RESET%  %PURPLE%[D]%RESET% %WHITE%Sort by Release Date ^(newest first^)%RESET%
echo %DARKGREY%-----------------------------------------------------------------------------------------------------%RESET%
echo   %PURPLE%[Number / s:Number]%RESET% %WHITE%Show App Info ^(e.g. 1, s:1^)%RESET%    %PURPLE%[i:Number]%RESET%  %WHITE%Install ^(e.g. i:1, i:1,2^)%RESET%
echo   %PURPLE%[0 / ENTER]%RESET%         %WHITE%Return to Search Menu%RESET%
echo %BLUE%=====================================================================================================%RESET%
echo.
set "installChoice="
set /p "installChoice= Selection: "
if not defined installChoice (
    if defined tempSearch del "%tempSearch%" >nul 2>&1
    goto :searchSoftwareMenu
)

set "cleanChoice=!installChoice: =!"
if "!cleanChoice!"=="" (
    if defined tempSearch del "%tempSearch%" >nul 2>&1
    goto :searchSoftwareMenu
)
if "!cleanChoice!"=="0" (
    if defined tempSearch del "%tempSearch%" >nul 2>&1
    goto :searchSoftwareMenu
)

if /i "!cleanChoice!"=="N" (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$lines = [System.IO.File]::ReadAllLines(\"%tempSearch%\", [System.Text.UTF8Encoding]::new($false)); $sorted = $lines | ForEach-Object { $p = $_ -split '\|'; [PSCustomObject]@{Line=$_; Name=$p[0]} } | Sort-Object Name; [System.IO.File]::WriteAllLines(\"%tempSearch%\", [string[]]($sorted.Line), [System.Text.UTF8Encoding]::new($false))" <nul
    goto :parseSearchResults
)

if /i "!cleanChoice!"=="D" (
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$lines = [System.IO.File]::ReadAllLines(\"%tempSearch%\", [System.Text.UTF8Encoding]::new($false)); $sorted = $lines | ForEach-Object { $p = $_ -split '\|'; $d = [datetime]::MinValue; if ($p[5] -ne 'Unknown' -and [datetime]::TryParse($p[5], [ref]$d)) {} else { $d = [datetime]::MinValue }; [PSCustomObject]@{Line=$_; Date=$d} } | Sort-Object Date -Descending; [System.IO.File]::WriteAllLines(\"%tempSearch%\", [string[]]($sorted.Line), [System.Text.UTF8Encoding]::new($false))" <nul
    goto :parseSearchResults
)

:: Parse prefix and index
set "isInstall=0"
set "firstChar=!cleanChoice:~0,1!"
if /i "!firstChar!"=="i" (
    set "isInstall=1"
    set "secondChar=!cleanChoice:~1,1!"
    if "!secondChar!"==":" (
        set "selectionList=!cleanChoice:~2!"
    ) else (
        set "selectionList=!cleanChoice:~1!"
    )
) else (
    set "isInstall=0"
    set "selectionList=!cleanChoice!"
    if "!firstChar!"=="?" (
        set "selectionList=!cleanChoice:~1!"
    )
    if /i "!firstChar!"=="s" (
        set "selectionList=!cleanChoice:~1!"
        if "!selectionList:~0,1!"==":" set "selectionList=!selectionList:~1!"
    )
)

:: Clear previous installer references
for /f "tokens=1 delims==" %%a in ('set installPkg 2^>nul') do set "%%a="
set "selectedCount=0"

if "!isInstall!"=="1" (
    set "cleanList=!selectionList:,= !"
    for %%a in (!cleanList!) do (
        set "idx=%%a"
        if defined searchPkgId[!idx!] (
            set /a selectedCount+=1
            for %%n in (!selectedCount!) do (
                set "installPkgId[%%n]=!searchPkgId[%%a]!"
                set "installPkgName[%%n]=!searchPkgName[%%a]!"
            )
        )
    )
    if !selectedCount! equ 0 (
        echo  %RED%No valid packages selected.%RESET%
        pause
        goto :displaySearchResults
    )
    goto :startInstallation
) else (
    if not defined searchPkgId[!selectionList!] (
        echo  %RED%Invalid selection.%RESET%
        pause
        goto :displaySearchResults
    )
    set "targetId=!searchPkgId[%selectionList%]!"
    set "targetName=!searchPkgName[%selectionList%]!"
    goto :showPackageDetails
)

:showPackageDetails
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%DETAILED INFORMATION: !targetName!%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   Fetching details, please wait...
echo.
set "isStoreInstall=0"
set "testId=!targetId:~0,6!"
if "!testId!"=="store:" (
    set "isStoreInstall=1"
    set "storeInstallName=!targetId:~6!"
)

if "!isStoreInstall!"=="1" (
    call store show "!storeInstallName!" < NUL
) else (
    call winget show --id "!targetId!" --accept-source-agreements < NUL
)
echo.
echo %BLUE%================================================================================%RESET%
echo.
echo  %CYAN%Press any key to return to search results...%RESET%
pause >nul
goto :displaySearchResults

:startInstallation
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%INSTALLING SOFTWARE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo  Ready to install !selectedCount! package^(s^):
for /l %%i in (1, 1, !selectedCount!) do (
    echo   %CYAN%-%RESET% !installPkgName[%%i]! [!installPkgId[%%i]!]
)
echo.
choice /c YN /n /m " Proceed with installation? [Y/N]: "
if errorlevel 2 goto :displaySearchResults

set "installScope="
if "!isAdminRaw!"=="Yes" (
    echo  %YELLOW%================================================================================%RESET%
    echo  %YELLOW%[WARNING] ELEVATED ENVIRONMENT DETECTED ^(ADMINISTRATOR^)%RESET%
    echo   To prevent bricking user-space applications and to ensure packages are
    echo   not installed into the incorrect elevated administrator's profile,
    echo   user-scoped installations are disabled in elevated mode.
    echo.
    echo   The installation scope is forced to: %WHITE%Machine ^(Global / Program Files^)%RESET%
    echo  %YELLOW%================================================================================%RESET%
    echo.
    set "installScope=--scope machine"
    pause
) else (
    echo  %CYAN%================================================================================%RESET%
    echo  %CYAN%[NOTE] STANDARD USER ENVIRONMENT DETECTED ^(NON-ELEVATED^)%RESET%
    echo   Active User: !TrueUser!
    echo   Installations requiring Administrator privileges will trigger a User Account
    echo   Control ^(UAC^) prompt. Please approve the prompt when requested.
    echo  %CYAN%================================================================================%RESET%
    echo.
)

echo.
for /l %%i in (1, 1, !selectedCount!) do (
    set "targetId=!installPkgId[%%i]!"
    set "targetName=!installPkgName[%%i]!"
    
    echo  Installing !targetName! ...
    echo.
    echo %date% %time%: Installing package !targetName! [!targetId!] >> "%logFile%"
    
    set "isStoreInstall=0"
    set "testId=!targetId:~0,6!"
    if "!testId!"=="store:" (
        set "isStoreInstall=1"
        set "storeInstallName=!targetId:~6!"
    )
    
    if exist "%temp%\winget_install.log" (
        del /f /q "%temp%\winget_install.log" >nul 2>&1
        if exist "%temp%\winget_install.log" rmdir /s /q "%temp%\winget_install.log" >nul 2>&1
    )
    if "!isStoreInstall!"=="1" (
        call store install "!storeInstallName!" < NUL
        set "installErr=!errorlevel!"
    ) else (
        if "!installScope!"=="" (
            call winget install --id "!targetId!" --accept-package-agreements --accept-source-agreements --log "%temp%\winget_install.log"
        ) else (
            call winget install --id "!targetId!" !installScope! --accept-package-agreements --accept-source-agreements --log "%temp%\winget_install.log"
        )
        set "installErr=!errorlevel!"
    )
    
    if !installErr! neq 0 (
        if exist "%temp%\winget_install.log" if not exist "%temp%\winget_install.log\*" (
            powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('log-tail', \"%temp%\winget_install.log\", $null)" <nul
        )
        echo.
        echo  %RED%Error: Installation of "!targetName!" failed with exit code !installErr!.%RESET%
        echo %date% %time%: Installation of !targetId! failed with exit code !installErr!. >> "%logFile%"
    ) else (
        echo.
        echo  %GREEN%Installation of "!targetName!" completed successfully!%RESET%
        set /a sessInstalled+=1
        echo %date% %time%: Installation of !targetId! completed successfully. >> "%logFile%"
    )
    if exist "%temp%\winget_install.log" (
        del /f /q "%temp%\winget_install.log" >nul 2>&1
        if exist "%temp%\winget_install.log" rmdir /s /q "%temp%\winget_install.log" >nul 2>&1
    )
    echo.
)
if "!isAdminRaw!"=="Yes" (
    echo.
    echo  %CYAN%Applying AppData sandbox and permission integrity guard...%RESET%
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('heal-appdata-acl', 'quiet', $null)" <nul
)
pause
if defined tempSearch del "%tempSearch%" >nul 2>&1
goto :searchSoftwareMenu


:listOutdated
for /f "tokens=1 delims==" %%a in ('set pkg 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set selected 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set result 2^>nul') do set "%%a="

set "dlStatus=default"
set "tempDlStatus=%temp%\winget_dl_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('winget-downloader-get', $null, $null); if ($null -eq $res) { $res = 'default' }; [System.IO.File]::WriteAllLines(\"%tempDlStatus%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" >nul 2>&1 <nul
if exist "%tempDlStatus%" (
    set /p "dlStatus=" < "%tempDlStatus%"
    del "%tempDlStatus%" >nul 2>&1
)
set "dlDisplay=%YELLOW%Standard [Slow]%RESET%"
if "!dlStatus!"=="wininet" set "dlDisplay=%GREEN%WinINet [Fast]%RESET%"
cls
echo %BLUE%=====================================================================================================%RESET%
echo   %WHITE%MANAGE AVAILABLE SOFTWARE UPDATES%RESET%
echo %BLUE%=====================================================================================================%RESET%
echo.
echo  %YELLOW%Fetching the latest package data, please wait...%RESET%
echo.
echo %date% %time%: Fetching outdated list >> "%logFile%"

set "outdatedErr="
call :getOutdatedList
if errorlevel 1 (
    echo.
    echo  %RED%Error fetching outdated packages:%RESET%
    echo  !outdatedErr!
    echo.
    pause
    goto :mainMenu
)

:displayOutdated
cls
echo %BLUE%=====================================================================================================%RESET%
echo   %WHITE%MANAGE AVAILABLE SOFTWARE UPDATES%RESET%
echo %BLUE%=====================================================================================================%RESET%
echo   %GREY%Active User :%RESET% %WHITE%!TrueUser!%RESET%   ^|   %GREY%Administrator :%RESET% %isAdmin%   ^|   %GREY%Winget Speed :%RESET% !dlDisplay!
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
set "unkBadge=%GREEN%Hidden%RESET%"
if "!includeUnknownVer!"=="1" set "unkBadge=%YELLOW%Shown%RESET%"
set "excBadge=%GREEN%Auto-Excluded%RESET%"
if not "!excludeSelfUpdating!"=="1" set "excBadge=%YELLOW%Disabled%RESET%"
if "!isAdminRaw!"=="Yes" (
    set "usrBadge=%GREEN%Hidden ^(Safe^)%RESET%"
    if "!includeUserScopeAdmin!"=="1" set "usrBadge=%YELLOW%Shown%RESET%"
    echo   %GREY%Safety Filters :%RESET% Unknown-Ver: !unkBadge! %GREY%^|%RESET% Launchers: !excBadge! %GREY%^|%RESET% User-Scope: !usrBadge!
) else (
    echo   %GREY%Safety Filters :%RESET% Unknown-Ver: !unkBadge! %GREY%^|%RESET% Launchers: !excBadge! %GREY%^|%RESET% %CYAN%[Requires UAC]%RESET% %GREY%= Admin prompt%RESET%
)
echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%

if %pkgCount% equ 0 (
    echo  %GREEN%No outdated packages found. Your system is up to date!%RESET%
    echo.
) else (
    echo   %CYAN%Standard Software Updates ^(via Winget^) - %pkgCount% Available:%RESET%
    echo   [#]   Package Name                     Current Ver             New Ver
    echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
    for /l %%i in (1, 1, %pkgCount%) do (
        set "idxPad=  "
        if %%i lss 10 set "idxPad=   "
        if %%i geq 100 set "idxPad= "
        set "displayName=!pkgName[%%i]!                                "
        set "displayName=!displayName:~0,31!"
        set "displayVer=!pkgVer[%%i]!                    "
        set "displayVer=!displayVer:~0,20!"
        set "displayNew=!pkgNew[%%i]!                    "
        set "displayNew=!displayNew:~0,20!"
        set "scopeLabel="
        if "!pkgScope[%%i]!"=="user" (
            set "scopeLabel=  %YELLOW%[User Scope]%RESET%"
        ) else (
            if "!isAdminRaw!"=="No" (
                set "scopeLabel=  %CYAN%[Requires UAC]%RESET%"
            )
        )
        echo   [%CYAN%%%i%RESET%]!idxPad!!displayName!  !displayVer! -^> !displayNew!!scopeLabel!
    )
    echo %BLUE%-----------------------------------------------------------------------------------------------------%RESET%
)
echo %BLUE%--- %CYAN%::: CHOOSE ACTIONS / SUBCHOICES :::%BLUE% -------------------------------------------------------------%RESET%
if %pkgCount% gtr 0 (
    echo   %WHITE%Update:%RESET% Enter numbers ^(e.g. 1, 3, 5-7^) or '%GREEN%A%WHITE%' to update selected packages
    echo   %PURPLE%[s:Number]%RESET% %WHITE%Show information about application ^(s:1^)%RESET%  %GREY%^|%RESET%  %PURPLE%[p:Number]%RESET% %WHITE%Pin / Exclude app ^(p:1^)%RESET%
)
echo   %PURPLE%[P]%RESET% %WHITE%Manage Pinned Apps ^(winget pin^)%RESET%         %PURPLE%[D]%RESET% %WHITE%Winget Speed: !dlDisplay!
echo   %PURPLE%[K]%RESET% %WHITE%Toggle Unknown-Ver ^(--include-unknown^)%RESET%  %PURPLE%[S]%RESET% %WHITE%Microsoft Store Updates ^(Store CLI^)%RESET%
if "!isAdminRaw!"=="Yes" (
    echo   %PURPLE%[U]%RESET% %WHITE%Toggle User-Scoped Apps ^(Admin Mode^)%RESET%   %PURPLE%[R]%RESET% %WHITE%Refresh / Re-scan Updates%RESET%
    echo   %PURPLE%[0]%RESET% %WHITE%Return to Main Menu ^(or press [ENTER]^)%RESET%
) else (
    echo   %PURPLE%[R]%RESET% %WHITE%Refresh / Re-scan Updates%RESET%               %PURPLE%[0]%RESET% %WHITE%Return to Main Menu ^([ENTER]^)%RESET%
)
echo %BLUE%=====================================================================================================%RESET%
echo.
set "selection="
set /p "selection= Selection: "

if not defined selection goto :mainMenu

set "tempSelection=!selection!"
set "tempSelection=!tempSelection: =!"
if "!tempSelection!"=="" goto :mainMenu

if "!tempSelection!"=="0" goto :mainMenu
if /i "!tempSelection!"=="U" (
    if "!isAdminRaw!"=="Yes" (
        if "!includeUserScopeAdmin!"=="0" (
            set "includeUserScopeAdmin=1"
        ) else (
            set "includeUserScopeAdmin=0"
        )
    )
    goto :listOutdated
)
if /i "!tempSelection!"=="K" (
    if "!includeUnknownVer!"=="0" (
        set "includeUnknownVer=1"
    ) else (
        set "includeUnknownVer=0"
    )
    goto :listOutdated
)
if /i "!tempSelection!"=="P" goto :managePinsMenu
if /i "!tempSelection!"=="D" (
    set "dlReturnLabel=:displayOutdated"
    goto :configureDownloader
)
if /i "!tempSelection!"=="S" goto :storeUpdatesFlow
if /i "!tempSelection!"=="R" goto :listOutdated

if %pkgCount% equ 0 (
    goto :displayOutdated
)

:: Check for Show Package Information prefix (e.g. s1, S1, s:1, ?1)
set "firstChar=!tempSelection:~0,1!"
set "restChars=!tempSelection:~1!"
set "isShowInfo=0"
if /i "!firstChar!"=="s" if defined restChars set "isShowInfo=1"
if "!firstChar!"=="?" if defined restChars set "isShowInfo=1"
if "!isShowInfo!"=="1" (
    if "!restChars:~0,1!"==":" set "restChars=!restChars:~1!"
    if not defined pkgId[!restChars!] (
        echo  %RED%Invalid package number: !restChars!%RESET%
        pause
        goto :displayOutdated
    )
    for %%i in (!restChars!) do (
        set "targetId=!pkgId[%%i]!"
        set "targetName=!pkgName[%%i]!"
        set "targetVer=!pkgVer[%%i]!"
        set "targetNew=!pkgNew[%%i]!"
    )
    goto :showOutdatedPackageDetails
)

:: Check for Pin Package prefix (e.g. p1, P1, p:1)
set "isPinPkg=0"
if /i "!firstChar!"=="p" if defined restChars set "isPinPkg=1"
if "!isPinPkg!"=="1" (
    if "!restChars:~0,1!"==":" set "restChars=!restChars:~1!"
    if not defined pkgId[!restChars!] (
        echo  %RED%Invalid package number: !restChars!%RESET%
        pause
        goto :displayOutdated
    )
    for %%i in (!restChars!) do (
        set "targetId=!pkgId[%%i]!"
        set "targetName=!pkgName[%%i]!"
    )
    goto :pinOutdatedPackage
)

:: Handle 'All' selection
if /i "!selection!"=="A" set "selection=1-%pkgCount%"
if /i "!selection!"=="ALL" set "selection=1-%pkgCount%"

:: Parse selection (comma-separated and ranges)
set "selectedCount=0"
set "cleanSelection=!selection!"
set "cleanSelection=!cleanSelection: -=-!"
set "cleanSelection=!cleanSelection:- =-!"
set "cleanSelection=!cleanSelection:,= !"

for %%a in (!cleanSelection!) do (
    set "item=%%a"
    set "isRange=0"
    if not "!item!"=="!item:-=!" set "isRange=1"
    
    if "!isRange!"=="1" (
        set "rStart="
        set "rEnd="
        for /f "tokens=1,2 delims=-" %%b in ("!item!") do (
            set /a rStart=%%b
            set /a rEnd=%%c
        )
        if defined rStart if defined rEnd (
            for /l %%i in (!rStart!, 1, !rEnd!) do (
                if defined pkgId[%%i] (
                    set /a selectedCount+=1
                    for %%n in (!selectedCount!) do (
                        set "selectedId[%%n]=!pkgId[%%i]!"
                        set "selectedName[%%n]=!pkgName[%%i]!"
                        set "selectedVer[%%n]=!pkgVer[%%i]!"
                        set "selectedNew[%%n]=!pkgNew[%%i]!"
                        set "selectedScope[%%n]=!pkgScope[%%i]!"
                    )
                )
            )
        )
    ) else (
        if defined pkgId[%%a] (
            set /a selectedCount+=1
            for %%n in (!selectedCount!) do (
                set "selectedId[%%n]=!pkgId[%%a]!"
                set "selectedName[%%n]=!pkgName[%%a]!"
                set "selectedVer[%%n]=!pkgVer[%%a]!"
                set "selectedNew[%%n]=!pkgNew[%%a]!"
                set "selectedScope[%%n]=!pkgScope[%%a]!"
            )
        )
    )
)

if !selectedCount! equ 0 (
    echo  %RED%No valid packages selected.%RESET%
    pause
    goto :displayOutdated
)

:: Automatically move Windows Terminal to the end of the update queue when updating multiple packages
set "terminalReordered=0"
if !selectedCount! gtr 1 (
    set "nonTermCount=0"
    set "termCount=0"
    for /l %%i in (1, 1, !selectedCount!) do (
        set "isWinTerm=0"
        if /i "!selectedId[%%i]!"=="Microsoft.WindowsTerminal" set "isWinTerm=1"
        if /i "!selectedId[%%i]!"=="Microsoft.WindowsTerminal.Preview" set "isWinTerm=1"
        if /i "!selectedId[%%i]!"=="9N0DX20HK701" set "isWinTerm=1"
        if /i "!selectedName[%%i]!"=="Windows Terminal" set "isWinTerm=1"
        if /i "!selectedName[%%i]!"=="Windows Terminal Preview" set "isWinTerm=1"
        if "!isWinTerm!"=="1" (
            set /a termCount+=1
            for %%t in (!termCount!) do (
                set "termId[%%t]=!selectedId[%%i]!"
                set "termName[%%t]=!selectedName[%%i]!"
                set "termVer[%%t]=!selectedVer[%%i]!"
                set "termNew[%%t]=!selectedNew[%%i]!"
                set "termScope[%%t]=!selectedScope[%%i]!"
            )
            if %%i lss !selectedCount! set "terminalReordered=1"
        ) else (
            set /a nonTermCount+=1
            for %%n in (!nonTermCount!) do (
                set "ordId[%%n]=!selectedId[%%i]!"
                set "ordName[%%n]=!selectedName[%%i]!"
                set "ordVer[%%n]=!selectedVer[%%i]!"
                set "ordNew[%%n]=!selectedNew[%%i]!"
                set "ordScope[%%n]=!selectedScope[%%i]!"
            )
        )
    )
    if !termCount! gtr 0 if !nonTermCount! gtr 0 (
        set "newIdx=0"
        for /l %%n in (1, 1, !nonTermCount!) do (
            set /a newIdx+=1
            for %%x in (!newIdx!) do (
                set "selectedId[%%x]=!ordId[%%n]!"
                set "selectedName[%%x]=!ordName[%%n]!"
                set "selectedVer[%%x]=!ordVer[%%n]!"
                set "selectedNew[%%x]=!ordNew[%%n]!"
                set "selectedScope[%%x]=!ordScope[%%n]!"
            )
        )
        for /l %%t in (1, 1, !termCount!) do (
            set /a newIdx+=1
            for %%x in (!newIdx!) do (
                set "selectedId[%%x]=!termId[%%t]!"
                set "selectedName[%%x]=!termName[%%t]!"
                set "selectedVer[%%x]=!termVer[%%t]!"
                set "selectedNew[%%x]=!termNew[%%t]!"
                set "selectedScope[%%x]=!termScope[%%t]!"
            )
        )
    )
)

echo.
echo  %WHITE%Ready to update !selectedCount! package^(s^):%RESET%
for /l %%i in (1, 1, !selectedCount!) do (
    set "queueNote="
    if !selectedCount! gtr 1 (
        if /i "!selectedId[%%i]!"=="Microsoft.WindowsTerminal" set "queueNote= %YELLOW%[Queued Last - Active Terminal]%RESET%"
        if /i "!selectedId[%%i]!"=="Microsoft.WindowsTerminal.Preview" set "queueNote= %YELLOW%[Queued Last - Active Terminal]%RESET%"
        if /i "!selectedId[%%i]!"=="9N0DX20HK701" set "queueNote= %YELLOW%[Queued Last - Active Terminal]%RESET%"
        if /i "!selectedName[%%i]!"=="Windows Terminal" set "queueNote= %YELLOW%[Queued Last - Active Terminal]%RESET%"
    )
    echo   %CYAN%-%RESET% !selectedName[%%i]! [!selectedVer[%%i]! -^> !selectedNew[%%i]!]!queueNote!
)
if "!terminalReordered!"=="1" (
    echo.
    echo  %CYAN%[INFO] Windows Terminal was automatically placed last in the queue so other%RESET%
    echo  %CYAN%       updates finish before the terminal window restarts.%RESET%
)
echo.

set "hasUserScopedSelected=0"
set "hasMachineScopedSelected=0"
for /l %%i in (1, 1, !selectedCount!) do (
    if "!selectedScope[%%i]!"=="user" (
        set "hasUserScopedSelected=1"
    )
    if "!selectedScope[%%i]!"=="machine" (
        set "hasMachineScopedSelected=1"
    )
)

set "forceMachineScope=0"
set "skipUserScope=0"
if "!isAdminRaw!"=="Yes" if "!hasUserScopedSelected!"=="1" (
    echo  %YELLOW%================================================================================%RESET%
    echo  %YELLOW%[WARNING] ELEVATED UPGRADE OF USER-SCOPED PACKAGES DETECTED%RESET%
    echo   You have selected user-scoped package^(s^) to upgrade while running elevated.
    echo   This can corrupt folder permissions or cause sandbox crashes ^(e.g., Opera^).
    echo.
    echo   %CYAN%Options:%RESET%
    echo   [Y] Proceed anyway ^(standard behavior, permissions risk^)
    echo   [N] Cancel updates and return to menu
    echo   [M] Force Machine scope ^(upgrades system-wide to Program Files^)
    echo   [S] Skip user-scoped packages ^(upgrades only machine-scoped apps^)
    echo  %YELLOW%================================================================================%RESET%
    echo.
    choice /c YNMS /n /m " Select action [Y/N/M/S]: "
    set "userResponse=!errorlevel!"
    if "!userResponse!"=="2" goto :displayOutdated
    if "!userResponse!"=="3" set "forceMachineScope=1"
    if "!userResponse!"=="4" set "skipUserScope=1"
    goto :doUpgrade
)

if "!isAdminRaw!"=="No" if "!hasMachineScopedSelected!"=="1" (
    echo  %CYAN%================================================================================%RESET%
    echo  %CYAN%[NOTE] MACHINE-SCOPED UPGRADE DETECTED ^(UAC PROMPT^)%RESET%
    echo   Some selected packages are machine-scoped and require Administrator permission.
    echo   A User Account Control ^(UAC^) prompt may appear during the upgrade process.
    echo   Please accept the prompts to authorize the upgrades.
    echo  %CYAN%================================================================================%RESET%
    echo.
)

choice /c YN /n /m " Proceed with update? [Y/N]: "
if errorlevel 2 goto :displayOutdated

:doUpgrade
call :performUpdates
goto :listOutdated

:showOutdatedPackageDetails
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%DETAILED INFORMATION: !targetName! [!targetVer! -^> !targetNew!]%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   Fetching details, please wait...
echo.
set "isStoreInstall=0"
set "testId=!targetId:~0,6!"
if "!testId!"=="store:" (
    set "isStoreInstall=1"
    set "storeInstallName=!targetId:~6!"
)

if "!isStoreInstall!"=="1" (
    call store show "!storeInstallName!" < NUL
) else (
    call winget show --id "!targetId!" --accept-source-agreements < NUL
)
echo.
echo %BLUE%================================================================================%RESET%
echo.
echo  %CYAN%Press any key to return to software updates list...%RESET%
pause >nul
goto :displayOutdated

:pinOutdatedPackage
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%PIN / EXCLUDE APPLICATION FROM WINGET UPDATES%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Application :%RESET% %WHITE%!targetName!%RESET%
echo   %GREY%Package ID  :%RESET% %CYAN%!targetId!%RESET%
echo   %GREY%Command     :%RESET% %CYAN%winget pin add --id "!targetId!" --blocking --accept-source-agreements%RESET%
echo.
echo   Adding a blocking pin tells Winget to exclude this application from future
echo   Winget update scans and upgrades. The application can still update itself
echo   via its own built-in updater or be updated manually.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Pin '!targetName!' [!targetId!] now? [Y/N]: "
if errorlevel 2 goto :displayOutdated
echo.
echo  Applying Winget blocking pin for !targetName! [!targetId!]...
call winget pin add --id "!targetId!" --blocking --accept-source-agreements <nul
if !errorlevel! equ 0 (
    echo.
    echo  %GREEN%Successfully pinned "!targetName!" [!targetId!].%RESET%
    echo %date% %time%: Pinned package !targetName! [!targetId!] via winget pin. >> "%logFile%"
) else (
    echo.
    echo  %RED%Error: Failed to pin "!targetName!" [!targetId!].%RESET%
)
echo.
pause
goto :listOutdated


:managePinsMenu
for /f "tokens=1 delims==" %%a in ('set pinName 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set pinId 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set pinVer 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set pinType 2^>nul') do set "%%a="
set "pinCount=0"
set "tempPins=%temp%\winget_pins_%random%.txt"

powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('pin-list', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempPins%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul

if exist "%tempPins%" (
    for /f "usebackq tokens=1,2,3,4 delims=|" %%a in ("%tempPins%") do (
        set /a pinCount+=1
        set "pinName[!pinCount!]=%%a"
        set "pinId[!pinCount!]=%%b"
        set "pinVer[!pinCount!]=%%c"
        set "pinType[!pinCount!]=%%d"
    )
    del "%tempPins%" >nul 2>&1
)

cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%MANAGE PINNED AND EXCLUDED APPLICATIONS ^(WINGET PIN^)%RESET%
echo %BLUE%================================================================================%RESET%
if "!excludeSelfUpdating!"=="1" (
    echo   %GREY%Built-in Self-Updating Filter :%RESET% %GREEN%Active ^(Recommended^)%RESET%
) else (
    echo   %GREY%Built-in Self-Updating Filter :%RESET% %YELLOW%Disabled%RESET%
)
echo   %GREY%Auto-Protected Launchers      :%RESET% %WHITE%Battle.net, Epic Online Services / Launcher,%RESET%
echo                                   %WHITE%Steam, Discord, WSL, Ubisoft, EA App, OpenAL, GOG%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
if !pinCount! equ 0 (
    echo   %CYAN%User-Configured Winget Pins ^(winget pin list^):%RESET%
    echo   %GREY%No custom Winget package pins are currently registered.%RESET%
    echo.
) else (
    echo   %CYAN%User-Configured Winget Pins ^(winget pin list^):%RESET%
    echo   [#]   Package Name                        Package ID                      Pin Type
    echo %BLUE%--------------------------------------------------------------------------------%RESET%
    for /l %%i in (1, 1, !pinCount!) do (
        set "idxPad=  "
        if %%i lss 10 set "idxPad=   "
        if %%i geq 100 set "idxPad= "
        set "pDispName=!pinName[%%i]!                                    "
        set "pDispName=!pDispName:~0,34!"
        set "pDispId=!pinId[%%i]!                                "
        set "pDispId=!pDispId:~0,31!"
        echo   [%CYAN%%%i%RESET%]!idxPad!!pDispName! !pDispId! !pinType[%%i]!
    )
    echo %BLUE%--------------------------------------------------------------------------------%RESET%
    echo.
)
echo %BLUE%--- %CYAN%::: CHOOSE ACTIONS :::%BLUE% -----------------------------------------------------%RESET%
if !pinCount! gtr 0 (
    echo   %PURPLE%[u:Number]%RESET% %WHITE%Unpin App ^(e.g. u:1^)%RESET%             %PURPLE%[R]%RESET% %WHITE%Reset All Custom Winget Pins%RESET%
)
echo   %PURPLE%[A]%RESET% %WHITE%Add Custom Blocking Pin by ID%RESET%           %PURPLE%[E]%RESET% %WHITE%Toggle Launcher Auto-Exclusion%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Software Updates Menu ^(or press [ENTER]^)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
set "pinChoice="
set /p "pinChoice= Selection: "
if not defined pinChoice goto :listOutdated

set "cleanPinChoice=!pinChoice: =!"
if "!cleanPinChoice!"=="" goto :listOutdated
if "!cleanPinChoice!"=="0" goto :listOutdated

if /i "!cleanPinChoice!"=="E" (
    if "!excludeSelfUpdating!"=="1" (
        set "excludeSelfUpdating=0"
    ) else (
        set "excludeSelfUpdating=1"
    )
    goto :managePinsMenu
)

if /i "!cleanPinChoice!"=="A" goto :addPinManual
if /i "!cleanPinChoice!"=="R" goto :resetPinsConfirm

set "unpinIdx=!cleanPinChoice!"
set "firstPinChar=!unpinIdx:~0,1!"
if /i "!firstPinChar!"=="u" set "unpinIdx=!unpinIdx:~1!"
if "!unpinIdx:~0,1!"==":" set "unpinIdx=!unpinIdx:~1!"

if not defined pinId[!unpinIdx!] (
    echo  %RED%Invalid selection.%RESET%
    pause
    goto :managePinsMenu
)

for %%i in (!unpinIdx!) do (
    set "unpinTargetId=!pinId[%%i]!"
    set "unpinTargetName=!pinName[%%i]!"
)
echo.
echo   %GREY%Command :%RESET% %CYAN%winget pin remove --id "!unpinTargetId!"%RESET%
choice /c YN /n /m " Remove Winget pin for '!unpinTargetName!' [!unpinTargetId!]? [Y/N]: "
if errorlevel 2 goto :managePinsMenu
echo.
call winget pin remove --id "!unpinTargetId!" <nul
if !errorlevel! equ 0 (
    echo  %GREEN%Removed pin for "!unpinTargetName!" [!unpinTargetId!].%RESET%
    echo %date% %time%: Removed Winget pin for !unpinTargetName! [!unpinTargetId!]. >> "%logFile%"
) else (
    echo  %RED%Error: Failed to remove pin for "!unpinTargetName!".%RESET%
)
echo.
pause
goto :managePinsMenu

:addPinManual
echo.
set "manualPinId="
set /p "manualPinId= Enter exact Package ID to pin [e.g. Blizzard.BattleNet, or ENTER to cancel]: "
if not defined manualPinId goto :managePinsMenu
set "manualPinId=!manualPinId: =!"
if "!manualPinId!"=="" goto :managePinsMenu
echo.
echo   %GREY%Command :%RESET% %CYAN%winget pin add --id "!manualPinId!" --blocking --accept-source-agreements%RESET%
choice /c YN /n /m " Execute command to pin '!manualPinId!'? [Y/N]: "
if errorlevel 2 goto :managePinsMenu
echo.
call winget pin add --id "!manualPinId!" --blocking --accept-source-agreements <nul
if !errorlevel! equ 0 (
    echo  %GREEN%Successfully pinned "!manualPinId!".%RESET%
    echo %date% %time%: Manually pinned package !manualPinId! via winget pin. >> "%logFile%"
) else (
    echo  %RED%Error: Could not pin "!manualPinId!". Verify that the Package ID is installed.%RESET%
)
echo.
pause
goto :managePinsMenu

:resetPinsConfirm
if !pinCount! equ 0 goto :managePinsMenu
echo.
echo   %GREY%Command :%RESET% %CYAN%winget pin reset --force%RESET%
choice /c YN /n /m " Are you sure you want to remove ALL custom Winget pins? [Y/N]: "
if errorlevel 2 goto :managePinsMenu
echo.
call winget pin reset --force <nul
echo  %GREEN%All custom Winget pins have been reset.%RESET%
echo %date% %time%: Reset all custom Winget pins. >> "%logFile%"
echo.
pause
goto :managePinsMenu


:performUpdates
:: echo [DEBUG] Entered label: performUpdates (Line 287)
:: Trigger modern Enterprise AppManagement WMI Sync in the background (detached hidden process with isolated stdin)
start "" powershell -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance -Namespace 'Root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction SilentlyContinue | Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction SilentlyContinue" <nul >nul 2>&1

:: Trigger Native Scheduled App Updater Task in the background (detached hidden process with isolated stdin)
start "" powershell -WindowStyle Hidden -NoProfile -ExecutionPolicy Bypass -Command "Start-ScheduledTask -TaskPath '\Microsoft\Windows\WindowsUpdate' -TaskName 'Automatic App Update' -ErrorAction SilentlyContinue" <nul >nul 2>&1

:: Ensure any existing temporary log file or stale directory is completely cleared without interactive prompts
if exist "%temp%\winget_spec.log" (
    del /f /q "%temp%\winget_spec.log" >nul 2>&1
    if exist "%temp%\winget_spec.log" rmdir /s /q "%temp%\winget_spec.log" >nul 2>&1
)

set "successCount=0"
set "failCount=0"
set "noticeCount=0"

echo.
echo %BLUE%================================================================================%RESET%
echo   %WHITE%EXECUTING SOFTWARE UPGRADES [!selectedCount! Packages]%RESET%
echo %BLUE%================================================================================%RESET%

for /l %%k in (1, 1, !selectedCount!) do (
    set "currId=!selectedId[%%k]!"
    set "currName=!selectedName[%%k]!"
    set "currVer=!selectedVer[%%k]!"
    set "currNew=!selectedNew[%%k]!"
    
    echo.
    echo  [%YELLOW%%%k/!selectedCount!%RESET%] Updating !currName! ...
    echo      [!currVer! -^> !currNew!]
    if /i "!currId!"=="Microsoft.WindowsTerminal" (
        echo      %YELLOW%[NOTE] Updating Windows Terminal last. The terminal window may restart upon completion.%RESET%
    )
    if /i "!currName!"=="Windows Terminal" if /i not "!currId!"=="Microsoft.WindowsTerminal" (
        echo      %YELLOW%[NOTE] Updating Windows Terminal last. The terminal window may restart upon completion.%RESET%
    )
    
    if "!currId!"=="" (
        echo  %RED%Error: Package ID is missing for !currName!. Skipping...%RESET%
        set "result[%%k]=SKIPPED"
        set /a failCount+=1
    ) else (
        set "doSkipPkg=0"
        if "!skipUserScope!"=="1" if "!selectedScope[%%k]!"=="user" (
            set "doSkipPkg=1"
        )
        
        if "!doSkipPkg!"=="1" (
            echo  %YELLOW%Skipped user-scoped package in elevated run.%RESET%
            set "result[%%k]=SKIPPED"
            set /a noticeCount+=1
        ) else (
            echo %date% %time%: Updating package !currName! [!currId!] >> "%logFile%"
            
            :: Check if this is a Store CLI package
            set "isStorePkg=0"
            set "testId=!currId:~0,6!"
            if "!testId!"=="store:" (
                set "isStorePkg=1"
                set "storePkgName=!currId:~6!"
            )
            
            if exist "%temp%\winget_spec.log" (
                del /f /q "%temp%\winget_spec.log" >nul 2>&1
                if exist "%temp%\winget_spec.log" rmdir /s /q "%temp%\winget_spec.log" >nul 2>&1
            )
            if "!isStorePkg!"=="1" (
                call store update "!storePkgName!" --apply true < NUL
                set "err=!errorlevel!"
            ) else (
                set "useMachineScope=0"
                if "!forceMachineScope!"=="1" if "!selectedScope[%%k]!"=="user" (
                    set "useMachineScope=1"
                )
                set "unknownFlag="
                if "!currVer!"=="Unknown" set "unknownFlag=--include-unknown"
                if "!includeUnknownVer!"=="1" set "unknownFlag=--include-unknown"
                set "checkAppName=!currName!"
                set "checkAppId=!currId!"
                powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('check-running-app', $null, $null)" <nul
                set "isInteractiveUac=0"
                if "!isAdminRaw!"=="No" if "!selectedScope[%%k]!"=="machine" (
                    set "isInteractiveUac=1"
                )
                if "!isInteractiveUac!"=="1" (
                    echo  %CYAN%[INFO] Starting "!currName!" in interactive mode to allow UAC credential entry.%RESET%
                    echo         Please authorize the Administrator prompt if requested.
                    if "!useMachineScope!"=="1" (
                        call winget upgrade --id "!currId!" --scope machine !unknownFlag! --accept-package-agreements --accept-source-agreements --log "%temp%\winget_spec.log"
                    ) else (
                        call winget upgrade --id "!currId!" !unknownFlag! --accept-package-agreements --accept-source-agreements --log "%temp%\winget_spec.log"
                    )
                ) else (
                    if "!useMachineScope!"=="1" (
                        call winget upgrade --id "!currId!" --scope machine !unknownFlag! --accept-package-agreements --accept-source-agreements --silent --log "%temp%\winget_spec.log" <nul
                    ) else (
                        call winget upgrade --id "!currId!" !unknownFlag! --accept-package-agreements --accept-source-agreements --silent --log "%temp%\winget_spec.log" <nul
                    )
                )
                set "err=!errorlevel!"
                set "msiLogDiag=NONE"
                if !err! neq 0 (
                    if exist "%temp%\winget_spec.log" if not exist "%temp%\winget_spec.log\*" (
                        set "tempMsiDiag=%temp%\msi_diag_!random!.txt"
                        powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('check-msi-log', \"%temp%\winget_spec.log\", $null); if ($null -eq $res) { $res = 'NONE' }; [System.IO.File]::WriteAllLines(\"!tempMsiDiag!\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul
                        if exist "!tempMsiDiag!" (
                            set /p "msiLogDiag=" < "!tempMsiDiag!"
                            del "!tempMsiDiag!" >nul 2>&1
                        )
                    )
                )
                if "!msiLogDiag!"=="NEEDS_ALLUSERS" (
                    echo.
                    echo  %YELLOW%[DIAGNOSIS] MSI Exit Code 1603: Scope Mismatch ^(User vs. Everyone^)%RESET%
                    echo   Winget attempted a single-user update, but "!currName!" is already installed
                    echo   system-wide ^(for Everyone in Program Files^), causing MSI error 1603.
                    echo.
                    echo  %CYAN%[AUTO-RETRY] Retrying update for "!currName!" in system-wide mode ^(ALLUSERS=1^)...%RESET%
                    echo %date% %time%: Auto-retrying !currId! with ALLUSERS=1 for per-machine MSI. >> "%logFile%"
                    if exist "%temp%\winget_spec.log" (
                        del /f /q "%temp%\winget_spec.log" >nul 2>&1
                        if exist "%temp%\winget_spec.log" rmdir /s /q "%temp%\winget_spec.log" >nul 2>&1
                    )
                    if "!isAdminRaw!"=="No" (
                        echo  %CYAN%[INFO] Please authorize the Administrator ^(UAC^) prompt if requested.%RESET%
                        call winget upgrade --id "!currId!" !unknownFlag! --custom "ALLUSERS=1 MSIINSTALLPERUSER=" --accept-package-agreements --accept-source-agreements --log "%temp%\winget_spec.log"
                    ) else (
                        call winget upgrade --id "!currId!" !unknownFlag! --custom "ALLUSERS=1 MSIINSTALLPERUSER=" --accept-package-agreements --accept-source-agreements --silent --log "%temp%\winget_spec.log" <nul
                    )
                    set "err=!errorlevel!"
                )
            )
            
            if !err! equ 3010 (
                set "result[%%k]=SUCCESS"
                set /a successCount+=1
                set /a sessUpdated+=1
                set "RebootPending=Yes"
            set "RebootPendingDisplay= %YELLOW%[Reboot Pending]%RESET%"
                echo  %GREEN%Update for "!currName!" completed successfully ^(System restart required to finalize^).%RESET%
                echo %date% %time%: Package !currId! updated ^(Exit code 3010 - Reboot required^). >> "%logFile%"
            ) else if !err! equ -1978335177 (
                set "result[%%k]=SUCCESS"
                set /a successCount+=1
                set /a sessUpdated+=1
                set "RebootPending=Yes"
            set "RebootPendingDisplay= %YELLOW%[Reboot Pending]%RESET%"
                echo  %GREEN%Update for "!currName!" completed successfully ^(System restart required to finalize^).%RESET%
                echo %date% %time%: Package !currId! updated ^(Reboot required^). >> "%logFile%"
            ) else if !err! neq 0 (
                if !err! equ -1978335189 (
                    set "result[%%k]=NOTICE"
                    set /a noticeCount+=1
                    echo  %YELLOW%Notice: This update is available but not applicable to your system configuration.%RESET%
                    echo %date% %time%: Package !currId! update reported 'No applicable upgrade'. >> "%logFile%"
                ) else (
                    set "result[%%k]=FAILED"
                    set /a failCount+=1
                    if exist "%temp%\winget_spec.log" if not exist "%temp%\winget_spec.log\*" (
                        powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('log-tail', \"%temp%\winget_spec.log\", $null)" <nul
                    )
                    echo  %RED%Error: Update for "!currName!" failed with exit code !err!.%RESET%
                    echo %date% %time%: Package !currId! update failed with exit code !err!. >> "%logFile%"
                    if !err! equ -1978335090 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Installer Technology Mismatch ^(-1978335090 / 0x8A15008E^)%RESET%
                        echo   The newer package in Winget uses a different installer technology than the
                        echo   currently installed version. This software should be updated via its own
                        echo   launcher ^(e.g. Epic Games^) or by uninstalling and reinstalling manually.
                    )
                    if !err! equ -1978335166 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Interactive Installer Prompt Required ^(-1978335166 / 0x8A150042^)%RESET%
                        echo   This package requires manual install-location input that cannot be automated
                        echo   by Winget, or is a self-updating launcher ^(e.g. Battle.net^).
                    )
                    if !err! equ -1978335135 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Upgrade Not Supported by Manifest ^(-1978335135 / 0x8A150061^)%RESET%
                        echo   This application's publisher manifest blocks direct Winget upgrades.
                    )
                    if !err! equ -1978334963 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Application Currently Running ^(-1978334963 / 0x8A15010D^)%RESET%
                        echo   The application is currently open or running in the system tray.
                        echo   Close "!currName!" completely and try updating again.
                    )
                    if !err! equ -1978335184 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Application Files in Use ^(-1978335184 / 0x8A150030^)%RESET%
                        echo   Files belonging to "!currName!" are locked by a running process.
                        echo   Close the application ^(check the system tray^) and try again.
                    )
                    if !err! equ 1618 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Another Installation is Already in Progress ^(Exit Code 1618^)%RESET%
                        echo   Windows Installer ^(MSI^) is currently busy with another setup or background
                        echo   Windows Update. Wait 1-2 minutes and try updating "!currName!" again.
                    )
                    if !err! equ -1978335226 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Installer Prohibits Administrator Elevation ^(-1978335226 / 0x8A150006^)%RESET%
                        echo   This user-scoped installer refuses to run when launched as Administrator.
                        echo   Run this script normally ^(non-elevated^) to update "!currName!".
                    )
                    if !err! equ -1978335215 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Publisher Installer Checksum Mismatch ^(-1978335215 / 0x8A150011^)%RESET%
                        echo   The publisher recently updated the download file on their server before the
                        echo   Winget catalog hash was refreshed. This is not an error on your PC and will
                        echo   resolve automatically once the Winget catalog updates.
                    )
                    if !err! equ -2147009240 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] MSIX Package Requires Administrator Privileges ^(-2147009240 / 0x80073D28^)%RESET%
                        echo   This package requires Administrator elevation to install or update.
                        echo   Press [E] in the Main Menu to relaunch the script as Administrator.
                    )
                    if !err! equ -1978335159 (
                        echo.
                        echo  %YELLOW%[DIAGNOSIS] Installer Failed with General / MSI Error 1603 ^(-1978335159 / 0x8A150049^)%RESET%
                        echo   Common causes for MSI exit code 1603:
                        echo   1. A Windows restart is pending ^(check for [Reboot Pending] in Main Menu^).
                        echo   2. The package requires Administrator privileges ^(press [E] in Main Menu^).
                        echo   3. Files from the previous version are locked in the background.
                    )
                    if "!isStorePkg!"=="0" (
                        echo.
                        echo  %CYAN%[TIP] You can pin "!currName!" so Winget excludes it from future update scans.%RESET%
                        choice /c YN /n /m " Pin '!currName!' [!currId!] now to exclude it from future updates? [Y/N]: "
                        if !errorlevel! equ 1 (
                            echo  Applying Winget blocking pin for !currName! [!currId!]...
                            call winget pin add --id "!currId!" --blocking --accept-source-agreements <nul
                            if !errorlevel! equ 0 (
                                echo  %GREEN%Successfully pinned "!currName!". It will no longer appear in Winget updates.%RESET%
                                echo %date% %time%: Pinned package !currName! [!currId!] after failed upgrade. >> "%logFile%"
                                set "result[%%k]=PINNED"
                            )
                        )
                    )
                )
            ) else (
                set "result[%%k]=SUCCESS"
                set /a successCount+=1
                set /a sessUpdated+=1
                echo  %GREEN%Update for "!currName!" completed successfully.%RESET%
                echo %date% %time%: Package !currId! updated. >> "%logFile%"
            )
            if "!isAdminRaw!"=="Yes" if "!selectedScope[%%k]!"=="user" if "!useMachineScope!"=="0" (
                echo.
                echo  %CYAN%Applying sandbox and permission self-healing guard for !currName!...%RESET%
                powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('heal-appdata-acl', 'quiet', $null)" <nul
            )
        )
    )
    if exist "%temp%\winget_spec.log" (
        del /f /q "%temp%\winget_spec.log" >nul 2>&1
        if exist "%temp%\winget_spec.log" rmdir /s /q "%temp%\winget_spec.log" >nul 2>&1
    )
    rem Small delay to allow console/log buffer to settle
    ping -n 2 127.0.0.1 >nul
)

if "!isAdminRaw!"=="Yes" (
    echo.
    echo  %CYAN%Applying AppData sandbox and permission integrity guard...%RESET%
    powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('heal-appdata-acl', 'quiet', $null)" <nul
)

echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo   %WHITE%UPGRADE SYSTEM SUMMARY%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo  Total: !selectedCount! ^| Success: !successCount! ^| Failed: !failCount! ^| Notice: !noticeCount!
echo.
for /l %%k in (1, 1, !selectedCount!) do (
    set "resText=!result[%%k]!"
    set "nameText=!selectedName[%%k]!"
    if "!resText!"=="SUCCESS" (
        echo  [%%k/!selectedCount!] %GREEN%SUCCESS%RESET% : !nameText!
    ) else if "!resText!"=="PINNED" (
        echo  [%%k/!selectedCount!] %YELLOW%PINNED %RESET% : !nameText! ^(Excluded from future Winget updates^)
    ) else if "!resText!"=="FAILED" (
        echo  [%%k/!selectedCount!] %RED%FAILED %RESET% : !nameText!
    ) else if "!resText!"=="NOTICE" (
        echo  [%%k/!selectedCount!] %YELLOW%NOTICE %RESET% : !nameText!
    ) else (
        echo  [%%k/!selectedCount!] %CYAN%!resText!%RESET% : !nameText!
    )
)
echo.
echo %BLUE%================================================================================%RESET%
echo.
echo  %CYAN%Press any key to return...%RESET%
pause >nul
exit /b

:maintenanceMenu
set "dlStatus=default"
set "tempDlStatus=%temp%\winget_dl_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('winget-downloader-get', $null, $null); if ($null -eq $res) { $res = 'default' }; [System.IO.File]::WriteAllLines(\"%tempDlStatus%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" >nul 2>&1 <nul
if exist "%tempDlStatus%" (
    set /p "dlStatus=" < "%tempDlStatus%"
    del "%tempDlStatus%" >nul 2>&1
)

set "dlDisplay=%YELLOW%Standard [Slow]%RESET%"
if "!dlStatus!"=="wininet" set "dlDisplay=%GREEN%WinINet [Fast]%RESET%"

cls
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%WINSYSCLI LOGS AND EXPORT TOOLS%RESET%
echo %BLUE%--- %CYAN%::: ACTIONABLE UTILITIES :::%BLUE% -----------------------------------------------%RESET%
echo   %PURPLE%[1]%RESET% %WHITE%View Active Activity Log%RESET%
echo   %PURPLE%[2]%RESET% %RED%Purge System Activity Log%RESET%
echo   %PURPLE%[3]%RESET% %WHITE%Open Application Directory%RESET%
echo   %PURPLE%[4]%RESET% %WHITE%Optimize Winget Download Speed (Current: !dlDisplay!)%RESET%
echo   %PURPLE%[5]%RESET% %WHITE%Export or Import Installed Software List (Winget Backup)%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Main Menu (or press [ENTER])%RESET%
echo.
echo %BLUE%================================================================================%RESET%

set "choice="
set /p "choice= Selection: "
if not defined choice goto :mainMenu
if "!choice!"=="0" goto :mainMenu
if "!choice!"=="5" goto :backupSoftwareMenu
if "!choice!"=="4" (
    set "dlReturnLabel=:maintenanceMenu"
    goto :configureDownloader
)
if "!choice!"=="3" (
    explorer "%~dp0"
    goto :maintenanceMenu
)
if "!choice!"=="2" goto :clearLog
if "!choice!"=="1" goto :viewLog
goto :maintenanceMenu

:configureDownloader
if not defined dlReturnLabel set "dlReturnLabel=:maintenanceMenu"
cls
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%OPTIMIZE WINGET DOWNLOAD SPEED%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo  Winget's default downloader uses Delivery Optimization (P2P), which can be
echo  slow or get stuck. Switching to WinINet utilizes direct HTTP downloads.
echo.
echo   Current setting: !dlDisplay!
echo.
echo   [1] Switch to WinINet [Fast] ^(Recommended - Direct HTTP downloads^)
echo   [2] Switch to Standard [Slow] ^(Delivery Optimization / P2P^)
echo   [3] Restore original settings ^(from backup settings.json.bak^)
echo   [4] View current Winget settings file
echo   [0] Return to Previous Menu
echo.
echo %BLUE%================================================================================%RESET%
echo.
set "dlChoice="
set /p "dlChoice= Selection: "
if not defined dlChoice goto :returnFromDownloader
if "!dlChoice!"=="0" goto :returnFromDownloader
if "!dlChoice!"=="4" goto :viewSettings
if "!dlChoice!"=="3" goto :revertSettings
if "!dlChoice!"=="2" goto :setStandardDownloader
if "!dlChoice!"=="1" goto :setWinINet
goto :configureDownloader

:returnFromDownloader
if "!dlReturnLabel!"==":displayOutdated" goto :displayOutdated
goto :maintenanceMenu

:refreshDownloaderStatus
set "dlStatus=default"
set "tempDlStatus=%temp%\winget_dl_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('winget-downloader-get', $null, $null); if ($null -eq $res) { $res = 'default' }; [System.IO.File]::WriteAllLines(\"%tempDlStatus%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" >nul 2>&1 <nul
if exist "%tempDlStatus%" (
    set /p "dlStatus=" < "%tempDlStatus%"
    del "%tempDlStatus%" >nul 2>&1
)
set "WingetDownloader=!dlStatus!"
set "dlDisplay=%YELLOW%Standard [Slow]%RESET%"
set "WingetDownloadDisplay=%YELLOW%Standard [Slow]%RESET%"
if /i "!dlStatus!"=="wininet" (
    set "dlDisplay=%GREEN%WinINet [Fast]%RESET%"
    set "WingetDownloadDisplay=%GREEN%WinINet [Fast]%RESET%"
)
exit /b

:viewSettings
echo.
echo  Current Winget Settings:
echo %BLUE%--------------------------------------------------------------------------------%RESET%
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('winget-downloader-view', $null, $null)" <nul
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
pause
goto :configureDownloader

:setWinINet
echo.
echo  Configuring Winget settings to use WinINet [Fast]...
echo %date% %time%: Configuring Winget to use WinINet >> "%logFile%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('winget-downloader-set', 'wininet', $null)" <nul
call :refreshDownloaderStatus
echo.
pause
goto :returnFromDownloader

:setStandardDownloader
echo.
echo  Configuring Winget settings to use Standard [Slow] ^(Delivery Optimization^)...
echo %date% %time%: Configuring Winget to use Standard downloader >> "%logFile%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('winget-downloader-set', 'default', $null)" <nul
call :refreshDownloaderStatus
echo.
pause
goto :returnFromDownloader

:revertSettings
echo.
echo  Restoring original Winget settings from backup...
echo %date% %time%: Restoring original Winget settings from backup >> "%logFile%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('winget-downloader-revert', $null, $null)" <nul
call :refreshDownloaderStatus
echo.
pause
goto :returnFromDownloader

:backupSoftwareMenu
set "defaultBackupFile=%~dp0winget_packages_%COMPUTERNAME%.json"
set "backupExists=No ^(Not created yet^)"
if exist "!defaultBackupFile!" set "backupExists=%GREEN%Yes ^(Found in script directory^)%RESET%"
cls
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%EXPORT OR IMPORT INSTALLED SOFTWARE LIST ^(WINGET BACKUP^)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   Create a portable JSON backup of your Winget-managed software inventory,
echo   or restore software onto this PC from a previously exported JSON file.
echo.
echo   %GREY%Default Backup File :%RESET% %WHITE%!defaultBackupFile!%RESET%
echo   %GREY%Backup File Status  :%RESET% !backupExists!
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo   %PURPLE%[1]%RESET% %WHITE%Export Installed Software List to JSON ^(winget export^)%RESET%
echo   %PURPLE%[2]%RESET% %WHITE%Import / Restore Software List from JSON ^(winget import^)%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Maintenance Menu ^(or press [ENTER]^)%RESET%
echo.
echo %BLUE%================================================================================%RESET%
echo.
set "bkChoice="
set /p "bkChoice= Selection: "
if not defined bkChoice goto :maintenanceMenu
set "bkChoice=!bkChoice: =!"
if "!bkChoice!"=="" goto :maintenanceMenu
if "!bkChoice!"=="0" goto :maintenanceMenu
if "!bkChoice!"=="1" goto :exportWingetList
if "!bkChoice!"=="2" goto :importWingetList
goto :backupSoftwareMenu

:exportWingetList
echo.
echo   %GREY%Description :%RESET% %WHITE%Exports all Winget-tracked installed packages to a JSON file.%RESET%
echo   %GREY%Command     :%RESET% %CYAN%winget export -o "!defaultBackupFile!" --accept-source-agreements%RESET%
echo.
choice /c YN /n /m " Execute software list export now? [Y/N]: "
if errorlevel 2 goto :backupSoftwareMenu
echo.
echo  %YELLOW%Exporting installed software list, please wait...%RESET%
call winget export -o "!defaultBackupFile!" --accept-source-agreements <nul
if !errorlevel! equ 0 (
    echo.
    echo  %GREEN%Export completed successfully!%RESET%
    echo  %WHITE%Saved to: !defaultBackupFile!%RESET%
    echo %date% %time%: Exported Winget software list to !defaultBackupFile!. >> "%logFile%"
) else (
    echo.
    echo  %YELLOW%Export finished with warnings or errors ^(some non-Winget packages are skipped by design^).%RESET%
    if exist "!defaultBackupFile!" (
        echo  %GREEN%Backup file created at: !defaultBackupFile!%RESET%
        echo %date% %time%: Exported Winget software list to !defaultBackupFile!. >> "%logFile%"
    )
)
echo.
pause
goto :backupSoftwareMenu

:importWingetList
echo.
set "importTarget=!defaultBackupFile!"
if not exist "!importTarget!" (
    echo  %YELLOW%Default backup file not found: !defaultBackupFile!%RESET%
    set "customImport="
    set /p "customImport= Enter path to JSON backup file (or press [ENTER] to cancel): "
    if not defined customImport goto :backupSoftwareMenu
    set "importTarget=!customImport:"=!"
    if not exist "!importTarget!" (
        echo  %RED%Error: File "!importTarget!" does not exist.%RESET%
        pause
        goto :backupSoftwareMenu
    )
)
echo.
echo   %GREY%Description :%RESET% %WHITE%Installs missing packages listed in the JSON backup file.%RESET%
echo   %GREY%Command     :%RESET% %CYAN%winget import -i "!importTarget!" --ignore-unavailable --accept-package-agreements --accept-source-agreements%RESET%
echo.
choice /c YN /n /m " Execute software import from backup file now? [Y/N]: "
if errorlevel 2 goto :backupSoftwareMenu
echo.
echo  %YELLOW%Importing software packages from "!importTarget!", please wait...%RESET%
call winget import -i "!importTarget!" --ignore-unavailable --accept-package-agreements --accept-source-agreements <nul
echo.
echo  %GREEN%Import process finished.%RESET%
echo %date% %time%: Imported Winget software list from !importTarget!. >> "%logFile%"
echo.
pause
goto :backupSoftwareMenu


:storeUpdatesFlow
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%MICROSOFT STORE APP UPDATES ^(STORE CLI^)%RESET%
echo %BLUE%================================================================================%RESET%
echo.

:: Check if store CLI is available
where store.exe >nul 2>&1
if errorlevel 1 (
    echo  %RED%Error: Microsoft Store CLI ^(store.exe^) is not installed or not in PATH.%RESET%
    echo  %YELLOW%Please install the Store CLI to enable Microsoft Store app updates.%RESET%
    echo.
    pause
    goto :listOutdated
)

echo  %YELLOW%Scanning for available Microsoft Store app updates, please wait...%RESET%
echo.
echo %date% %time%: Querying Microsoft Store updates via store CLI >> "%logFile%"

:: Clear variables
for /f "tokens=1 delims==" %%a in ('set storeName 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set storePub 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set storeVer 2^>nul') do set "%%a="
for /f "tokens=1 delims==" %%a in ('set storeDate 2^>nul') do set "%%a="
set "storeCount=0"
set "tempStore=%temp%\store_updates_%random%.txt"

powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('store-updates', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempStore%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul

if exist "%tempStore%" (
    for /f "usebackq tokens=1,2,3,4 delims=|" %%a in ("%tempStore%") do (
        set "sCheck=%%a"
        if not "!sCheck:~0,6!"=="ERROR:" (
            set /a storeCount+=1
            set "storeName[!storeCount!]=%%a"
            set "storePub[!storeCount!]=%%b"
            set "storeVer[!storeCount!]=%%c"
            set "storeDate[!storeCount!]=%%d"
        )
    )
    del "%tempStore%" >nul 2>&1
)

cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%MICROSOFT STORE APP UPDATES ^(STORE CLI^)%RESET%
echo %BLUE%================================================================================%RESET%
echo   %GREY%Active User   :%RESET% %WHITE%!TrueUser!%RESET%
echo   %GREY%Administrator :%RESET% %isAdmin%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.

if !storeCount! equ 0 (
    echo  %GREEN%No pending Microsoft Store app updates found. All apps are up to date!%RESET%
    echo.
    echo  %CYAN%Press any key to return to software updates menu...%RESET%
    pause >nul
    goto :listOutdated
)

echo   %CYAN%Pending Microsoft Store Updates:%RESET%
echo   [#]  Package Name                        Publisher               New Version     Release Date
echo  %BLUE%--------------------------------------------------------------------------------%RESET%
for /l %%i in (1, 1, !storeCount!) do (
    set "dispName=!storeName[%%i]!"
    set "dispName=!dispName!                                    "
    set "dispName=!dispName:~0,35!"
    
    set "dispPub=!storePub[%%i]!"
    set "dispPub=!dispPub!                        "
    set "dispPub=!dispPub:~0,23!"

    set "dispVer=!storeVer[%%i]!"
    set "dispVer=!dispVer!                "
    set "dispVer=!dispVer:~0,15!"

    echo  [%CYAN%%%i%RESET%]  !dispName! !dispPub! !dispVer! !storeDate[%%i]!
)
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo   %CYAN%::: CHOOSE ACTIONS / SUBCHOICES :::%RESET%
echo   %WHITE%Enter numbers ^(e.g. 1, 3, 5-7^) or '%GREEN%A%WHITE%' to update selected Store apps%RESET%
echo   %PURPLE%[0]%RESET%  %WHITE%Return to Software Updates Menu%RESET%
echo %BLUE%================================================================================%RESET%
echo.

set "sSelect="
set /p "sSelect= Selection: "

if not defined sSelect goto :listOutdated

set "tempSSelect=!sSelect!"
set "tempSSelect=!tempSSelect: =!"
if "!tempSSelect!"=="" goto :listOutdated
if "!tempSSelect!"=="0" goto :listOutdated

:: Handle 'All' selection
if /i "!sSelect!"=="A" set "sSelect=1-!storeCount!"
if /i "!sSelect!"=="ALL" set "sSelect=1-!storeCount!"

:: Parse selection
set "selStoreCount=0"
set "cleanStoreSel=!sSelect!"
set "cleanStoreSel=!cleanStoreSel: -=-!"
set "cleanStoreSel=!cleanStoreSel:- =-!"
set "cleanStoreSel=!cleanStoreSel:,= !"

for %%a in (!cleanStoreSel!) do (
    set "item=%%a"
    set "isRange=0"
    if not "!item!"=="!item:-=!" set "isRange=1"
    
    if "!isRange!"=="1" (
        set "rStart="
        set "rEnd="
        for /f "tokens=1,2 delims=-" %%b in ("!item!") do (
            set /a rStart=%%b
            set /a rEnd=%%c
        )
        if defined rStart if defined rEnd (
            for /l %%i in (!rStart!, 1, !rEnd!) do (
                if defined storeName[%%i] (
                    set /a selStoreCount+=1
                    for %%n in (!selStoreCount!) do (
                        set "chosenStoreName[%%n]=!storeName[%%i]!"
                        set "chosenStoreVer[%%n]=!storeVer[%%i]!"
                    )
                )
            )
        )
    ) else (
        if defined storeName[%%a] (
            set /a selStoreCount+=1
            for %%n in (!selStoreCount!) do (
                set "chosenStoreName[%%n]=!storeName[%%a]!"
                set "chosenStoreVer[%%n]=!storeVer[%%a]!"
            )
        )
    )
)

if !selStoreCount! equ 0 (
    echo  %RED%No valid Store apps selected.%RESET%
    pause
    goto :storeUpdatesFlow
)

echo.
echo  %WHITE%Ready to update !selStoreCount! Microsoft Store app^(s^):%RESET%
for /l %%i in (1, 1, !selStoreCount!) do (
    echo   %CYAN%-%RESET% !chosenStoreName[%%i]! [!chosenStoreVer[%%i]!]
)
echo.

choice /c YN /n /m " Proceed with Microsoft Store update? [Y/N]: "
if errorlevel 2 goto :storeUpdatesFlow

echo.
echo %BLUE%================================================================================%RESET%
echo   %WHITE%EXECUTING MICROSOFT STORE APP UPDATES [!selStoreCount! Apps]%RESET%
echo %BLUE%================================================================================%RESET%

set "storeSuccess=0"
set "storeFail=0"

for /l %%k in (1, 1, !selStoreCount!) do (
    set "cName=!chosenStoreName[%%k]!"
    set "cVer=!chosenStoreVer[%%k]!"
    
    echo.
    echo  [%YELLOW%%%k/!selStoreCount!%RESET%] Updating !cName! [!cVer!] ...
    echo %date% %time%: Updating Store app !cName! >> "%logFile%"
    
    call store update "!cName!" --apply true < NUL
    set "sErr=!errorlevel!"
    
    if !sErr! neq 0 (
        set "storeRes[%%k]=FAILED"
        set /a storeFail+=1
        echo  %RED%Error: Update for "!cName!" failed with exit code !sErr!.%RESET%
        echo %date% %time%: Store app !cName! update failed with exit code !sErr!. >> "%logFile%"
    ) else (
        set "storeRes[%%k]=SUCCESS"
        set /a storeSuccess+=1
        set /a sessUpdated+=1
        echo  %GREEN%Update for "!cName!" completed successfully.%RESET%
        echo %date% %time%: Store app !cName! updated successfully. >> "%logFile%"
    )
    ping -n 2 127.0.0.1 >nul
)

echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo   %WHITE%MICROSOFT STORE UPGRADE SUMMARY%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
echo  Total: !selStoreCount! ^| Success: !storeSuccess! ^| Failed: !storeFail!
echo.
for /l %%k in (1, 1, !selStoreCount!) do (
    set "sResText=!storeRes[%%k]!"
    set "sNameText=!chosenStoreName[%%k]!"
    if "!sResText!"=="SUCCESS" (
        echo  [%%k/!selStoreCount!] %GREEN%SUCCESS%RESET% : !sNameText!
    ) else (
        echo  [%%k/!selStoreCount!] %RED%FAILED %RESET% : !sNameText!
    )
)
echo.
echo %BLUE%================================================================================%RESET%
echo.
echo  %CYAN%Press any key to return to software updates menu...%RESET%
pause >nul
goto :listOutdated


:windowsUpdateFlow
echo.
echo  %CYAN%Opening Windows Update in Windows Settings...%RESET%
echo %date% %time%: Opened Windows Update settings ^(ms-settings:windowsupdate^) >> "%logFile%"
start "" ms-settings:windowsupdate
goto :mainMenu

:clearLog
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%PURGING ACTIVE OPERATION LOG%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo  Are you sure you want to clear the log file?
choice /c YN /n /m " [Y/N]: "
if errorlevel 2 goto :maintenanceMenu
echo %date% %time%: Log file cleared by user > "%logFile%"
echo.
echo  %GREEN%Log file cleared.%RESET%
pause
goto :maintenanceMenu

:viewLog
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%VIEWING ACTIVE OPERATION LOG: %logFile%%RESET%
echo %BLUE%================================================================================%RESET%
if not exist "%logFile%" (
    echo.
    echo  Log file not found.
) else (
    type "%logFile%"
)
echo.
echo %BLUE%================================================================================%RESET%
echo.
echo  %CYAN%Press any key to return to the maintenance menu...%RESET%
pause >nul
goto :maintenanceMenu

:systemRepairMenu
cls
echo %BLUE%================================================================================%RESET%
if "!isAdminRaw!"=="No" (
    echo   %PURPLE%WINDOWS SYSTEM INTEGRITY AND REPAIR TOOLS%RESET%   %GREY%^(User: %WHITE%!TrueUser!%GREY% ^| Admin: %isAdmin%%GREY% - [E] Elevate^)%RESET%
) else (
    echo   %PURPLE%WINDOWS SYSTEM INTEGRITY AND REPAIR TOOLS%RESET%   %GREY%^(User: %WHITE%!TrueUser!%GREY% ^| Admin: %isAdmin%%GREY%^)%RESET%
)
echo %BLUE%--- %GREEN%::: SAFE MAINTENANCE AND DIAGNOSTICS (GREEN) :::%BLUE% ---------------------------%RESET%
echo   %PURPLE%[1]%RESET%  %WHITE%Create System Restore Point%RESET%          %GREY%- Backup system settings and registry [1-2m]%RESET%
echo   %PURPLE%[2]%RESET%  %WHITE%Launch Windows Disk Cleanup%RESET%          %GREY%- Delete temp files to free disk space [5-15m]%RESET%
echo   %PURPLE%[3]%RESET%  %WHITE%Clean Component Store (WinSxS)%RESET%       %GREY%- Prune outdated update backups [10-20m]%RESET%
echo   %PURPLE%[4]%RESET%  %WHITE%Network and Connectivity Repairs%RESET%     %GREY%- Sub-menu to fix connection dropouts [^<1m]%RESET%
echo %BLUE%--- %CYAN%::: STANDARD DIAGNOSTICS AND REPAIRS (BLUE) :::%BLUE% ----------------------------%RESET%
echo   %PURPLE%[5]%RESET%  %WHITE%Run System File Checker (SFC) Scan%RESET%   %GREY%- Repair corrupted Windows system files [5-15m]%RESET%
echo   %PURPLE%[6]%RESET%  %WHITE%Run DISM Image Servicing Repair%RESET%      %GREY%- Repair local Windows component image [10-30m]%RESET%
echo   %PURPLE%[7]%RESET%  %WHITE%Reset Microsoft Store Cache (WSReset)%RESET%%GREY%- Clear and reset Store cache database [^<1m]%RESET%
echo   %PURPLE%[8]%RESET%  %WHITE%Rebuild Windows Search Indexing%RESET%      %GREY%- Reset search database for missing items [5-15m]%RESET%
echo   %PURPLE%[9]%RESET%  %WHITE%Sequential Multi-Stage System Repair%RESET% %GREY%- Run DISM, SFC, and WSReset in sequence [20-50m]%RESET%
echo   %PURPLE%[10]%RESET% %WHITE%Repair AppData and Sandbox ACLs%RESET%      %GREY%- Fix broken Electron/Chromium permissions [1-2m]%RESET%
echo %BLUE%--- %RED%::: HIGH INSTABILITY AND CAUTIONARY REPAIRS (RED) :::%BLUE% ----------------------%RESET%
echo   %PURPLE%[11]%RESET% %WHITE%Storage Drive Integrity Scan (chkdsk)%RESET%%GREY%- Scan drive integrity online without reboot [10-60m]%RESET%
echo   %PURPLE%[12]%RESET% %WHITE%Reset Windows Update Agent and Cache%RESET% %GREY%- Wipe update database if updates fail [5-10m]%RESET%
echo   %PURPLE%[13]%RESET% %WHITE%Run Microsoft Safety Scanner (MSERT)%RESET% %GREY%- Scan for and remove malware via Defender [10-60m]%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "!isAdminRaw!"=="No" (
    echo   %PURPLE%[E]%RESET%  %YELLOW%Relaunch as Administrator ^(UAC^)%RESET%      %PURPLE%[0]%RESET% %WHITE%Return to Main Menu ^([ENTER]^)%RESET%
) else (
    echo   %PURPLE%[0]%RESET%  %WHITE%Return to Main Menu ^(or press [ENTER]^)%RESET%
)
echo %BLUE%================================================================================%RESET%

set "choice="
set /p "choice= Selection: "
if not defined choice goto :mainMenu
if "!choice!"=="0" goto :mainMenu
if /i "!choice!"=="E" goto :relaunchAdmin
if "!choice!"=="13" goto :safetyScanner
if "!choice!"=="12" goto :resetWindowsUpdate
if "!choice!"=="11" goto :checkDisk
if "!choice!"=="10" goto :healAppDataAcl
if "!choice!"=="9" goto :comprehensiveRepair
if "!choice!"=="8" goto :rebuildSearchIndex
if "!choice!"=="7" goto :wsReset
if "!choice!"=="6" goto :dismRestore
if "!choice!"=="5" goto :sfcScan
if "!choice!"=="4" goto :networkRepairMenu
if "!choice!"=="3" goto :componentStoreCleanup
if "!choice!"=="2" goto :diskCleanup
if "!choice!"=="1" goto :systemRestorePoint

goto :systemRepairMenu

:systemRestorePoint
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%CREATING SYSTEM RESTORE POINT%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Enables System Restore on %SystemDrive% and creates a restore point
echo                 backup of system files and registry settings.
echo   %GREY%Command(s)  :%RESET% %CYAN%Enable-ComputerRestore -Drive "%SystemDrive%\"%RESET%
echo                 %CYAN%Checkpoint-Computer -Description "MaintenanceRestorePoint" -RestorePointType MODIFY_SETTINGS%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute command(s) to create a System Restore Point? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
echo.
echo  %YELLOW%Initializing System Restore backup, please wait...%RESET%
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('restorepoint', $null, $null)" <nul
set "rpErr=%errorlevel%"

echo.
if %rpErr% equ 0 (
    echo  %GREEN%System Restore Point created successfully!%RESET%
    echo %date% %time%: System Restore Point created successfully. >> "%logFile%"
) else (
    echo  %RED%Error: Failed to create System Restore Point. Code: %rpErr%%RESET%
    echo %date% %time%: Failed to create System Restore Point. >> "%logFile%"
)
echo.
pause
goto :systemRepairMenu

:componentStoreCleanup
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%CLEANING WINDOWS COMPONENT STORE (WinSxS)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Analyzes the Windows Component Store ^(WinSxS^) and prunes
echo                 outdated update backup packages to reclaim disk space.
echo   %GREY%Command(s)  :%RESET% %CYAN%Dism /Online /Cleanup-Image /AnalyzeComponentStore%RESET%
echo                 %CYAN%Dism /Online /Cleanup-Image /StartComponentCleanup%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute DISM Component Store cleanup commands? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Starting Component Store Cleanup >> "%logFile%"
echo  1/2: Analyzing Component Store...
echo.
Dism /Online /Cleanup-Image /AnalyzeComponentStore
echo.
echo  2/2: Pruning outdated package backups...
echo.
Dism /Online /Cleanup-Image /StartComponentCleanup
set "ccErr=%errorlevel%"
echo.
if %ccErr% equ 0 (
    echo  %GREEN%Component Store cleanup completed successfully.%RESET%
    echo %date% %time%: Component Store cleanup completed successfully. >> "%logFile%"
) else (
    echo  %RED%Component Store cleanup failed with code %ccErr%.%RESET%
    echo %date% %time%: Component Store cleanup failed with code %ccErr%. >> "%logFile%"
)
echo.
pause
goto :systemRepairMenu

:rebuildSearchIndex
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%REBUILDING WINDOWS SEARCH INDEXING%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Stops the Windows Search service, sets the registry flag to
echo                 rebuild the search catalog from scratch, and restarts the service.
echo   %GREY%Command(s)  :%RESET% %CYAN%Stop-Service -Name "wsearch" -Force%RESET%
echo                 %CYAN%Set-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows Search" -Name "RebuildIndex" -Value 1%RESET%
echo                 %CYAN%Start-Service -Name "wsearch"%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute commands to rebuild the Windows Search Index? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
echo.
echo  %YELLOW%Triggering Windows Search Index rebuild, please wait...%RESET%
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('rebuildsearch', $null, $null)" <nul
set "rsErr=%errorlevel%"

echo.
if %rsErr% equ 0 (
    echo  %GREEN%Search index rebuild triggered successfully!%RESET%
    echo  %GREEN%Indexing will run in the background. Search results may be incomplete until finished.%RESET%
    echo %date% %time%: Windows Search index rebuild triggered successfully. >> "%logFile%"
) else (
    echo  %RED%Error: Failed to rebuild Search Index. Code: %rsErr%%RESET%
    echo %date% %time%: Failed to rebuild Search Index. >> "%logFile%"
)
echo.
pause
goto :systemRepairMenu

:resetWindowsUpdate
cls
echo %BLUE%================================================================================%RESET%
echo   %RED%RESETTING WINDOWS UPDATE AGENT AND CACHE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Stops Windows Update services, renames downloaded update cache
echo                 folders ^(SoftwareDistribution and catroot2^), and restarts services.
echo   %GREY%Command(s)  :%RESET% %CYAN%net stop wuauserv / cryptSvc / bits / msiserver%RESET%
echo                 %CYAN%ren "%SystemRoot%\SoftwareDistribution" "SoftwareDistribution.bak"%RESET%
echo                 %CYAN%ren "%SystemRoot%\System32\catroot2" "catroot2.bak"%RESET%
echo                 %CYAN%net start wuauserv / cryptSvc / bits / msiserver%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo  %RED%WARNING: This will stop Windows Update services and reset all downloaded%RESET%
echo  %RED%update cache files. Use only if Windows Update is failing or stuck.%RESET%
echo.
choice /c YN /n /m " Execute Windows Update Agent and Cache reset commands? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Initiating Windows Update Agent and Cache Reset >> "%logFile%"
echo  1/3: Stopping update services...
net stop wuauserv
net stop cryptSvc
net stop bits
net stop msiserver

echo.
echo  Waiting 5 seconds for services to release directory handles...
ping -n 6 127.0.0.1 >nul

echo.
echo  2/3: Purging update cache folders...
rd /s /q "%SystemRoot%\SoftwareDistribution.bak" >nul 2>&1
rd /s /q "%SystemRoot%\System32\catroot2.bak" >nul 2>&1

ren "%SystemRoot%\SoftwareDistribution" "SoftwareDistribution.bak"
ren "%SystemRoot%\System32\catroot2" "catroot2.bak"

echo.
echo  3/3: Restarting update services...
net start wuauserv
net start cryptSvc
net start bits
net start msiserver

echo.
echo  %GREEN%Windows Update Agent and Cache reset completed successfully.%RESET%
echo  %GREEN%A clean database will be built on the next check.%RESET%
echo %date% %time%: Windows Update Agent and Cache reset completed. >> "%logFile%"
echo.
pause
goto :systemRepairMenu

:comprehensiveRepair
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RUNNING MULTI-STAGE SYSTEM REPAIR CONTEXT%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Repairs the Windows component store image, verifies and repairs
echo                 protected system files, and resets the Microsoft Store cache.
echo   %GREY%Command(s)  :%RESET% %CYAN%1. Dism /Online /Cleanup-Image /RestoreHealth%RESET%
echo                 %CYAN%2. sfc /scannow%RESET%
echo                 %CYAN%3. wsreset.exe%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo  %YELLOW%WARNING: This will run DISM, SFC, and WSReset sequentially.%RESET%
echo  This process takes 20-50 minutes and requires heavy system resources.
echo.
choice /c YN /n /m " Execute Sequential Multi-Stage Repair commands? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo %date% %time%: Starting Comprehensive System Repair >> "%logFile%"
set "compErr=0"
echo.
echo  1/3: Repairing Windows Image (DISM)...
call Dism /Online /Cleanup-Image /RestoreHealth
set "dismStepErr=!errorlevel!"
if !dismStepErr! neq 0 (
    set "compErr=1"
    echo %date% %time%: Comprehensive Repair - DISM exited with code !dismStepErr!. >> "%logFile%"
)
echo.
echo  2/3: Checking System Files (SFC)...
sfc /scannow
set "sfcStepErr=!errorlevel!"
if !sfcStepErr! neq 0 (
    set "compErr=1"
    echo %date% %time%: Comprehensive Repair - SFC exited with code !sfcStepErr!. >> "%logFile%"
)
echo.
echo  3/3: Resetting Windows Store Cache...
wsreset.exe
set "wsStepErr=!errorlevel!"
if !wsStepErr! neq 0 (
    set "compErr=1"
    echo %date% %time%: Comprehensive Repair - WSReset exited with code !wsStepErr!. >> "%logFile%"
)
echo.
if "!compErr!"=="0" (
    echo  %GREEN%Comprehensive System Repair completed successfully.%RESET%
    echo %date% %time%: Comprehensive System Repair completed successfully. >> "%logFile%"
) else (
    echo  %YELLOW%Comprehensive System Repair finished with one or more warnings/errors ^(DISM: !dismStepErr!, SFC: !sfcStepErr!, WSReset: !wsStepErr!^).%RESET%
    echo %date% %time%: Comprehensive System Repair finished with warnings/errors. >> "%logFile%"
)
echo.
pause
goto :systemRepairMenu

:sfcScan
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RUNNING SYSTEM FILE CHECKER SCAN (SFC)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Scans all protected Windows system files and repairs corrupted
echo                 files using a healthy local cached copy.
echo   %GREY%Command     :%RESET% %CYAN%sfc /scannow%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute 'sfc /scannow' now? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Running System File Checker >> "%logFile%"

sfc /scannow
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: SFC scan completed successfully.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: SFC found integrity violations or encountered an error (Code: %err%).%RESET%

if %err% equ 0 echo %date% %time%: System File Checker finished successfully. >> "%logFile%"
if %err% neq 0 echo %date% %time%: System File Checker finished with exit code %err%. >> "%logFile%"

echo.
pause
goto :systemRepairMenu


:dismRestore
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RUNNING DEPLOYMENT IMAGE SERVICING REPAIR (DISM)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Scans the Windows component store image for corruption and
echo                 performs repairs automatically using Windows Update.
echo   %GREY%Command     :%RESET% %CYAN%Dism /Online /Cleanup-Image /RestoreHealth%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute 'Dism /Online /Cleanup-Image /RestoreHealth' now? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Repairing Windows image health >> "%logFile%"

call Dism /Online /Cleanup-Image /RestoreHealth
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: DISM RestoreHealth completed successfully.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: DISM failed to repair the image or encountered an error (Code: %err%).%RESET%

if %err% equ 0 echo %date% %time%: DISM RestoreHealth finished successfully. >> "%logFile%"
if %err% neq 0 echo %date% %time%: DISM RestoreHealth finished with exit code %err%. >> "%logFile%"

echo.
pause
goto :systemRepairMenu

:checkDisk
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RUNNING STORAGE DRIVE INTEGRITY SCAN (CHKDSK)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Scans the integrity of the file system and metadata on %SystemDrive%
echo                 online without requiring a volume lock or reboot.
echo   %GREY%Command     :%RESET% %CYAN%chkdsk %SystemDrive% /scan%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute 'chkdsk %SystemDrive% /scan' now? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Checking for file system errors (chkdsk) >> "%logFile%"

chkdsk %SystemDrive% /scan
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: Check Disk completed successfully.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: Check Disk found issues or encountered an error (Code: %err%).%RESET%

if %err% equ 0 echo %date% %time%: Check Disk finished successfully. >> "%logFile%"
if %err% neq 0 echo %date% %time%: Check Disk finished with exit code %err%. >> "%logFile%"

echo.
pause
goto :systemRepairMenu

:diskCleanup
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%LAUNCHING DISK CLEANUP UTILITY%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Launches the Windows Disk Cleanup utility to free up disk space
echo                 by deleting temporary and unnecessary files.
echo   %GREY%Command     :%RESET% %CYAN%cleanmgr.exe%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Execute 'cleanmgr.exe' now? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Launching Disk Cleanup >> "%logFile%"

cleanmgr.exe
echo.
echo  %GREEN%Operation Completed: Disk Cleanup launcher closed.%RESET%
echo.
pause
goto :systemRepairMenu

:wsReset
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RESETTING MICROSOFT STORE CACHE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Clears and resets the Microsoft Store local cache database
echo                 without removing installed applications.
echo   %GREY%Command     :%RESET% %CYAN%wsreset.exe%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Execute 'wsreset.exe' now? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1

echo.
echo %date% %time%: Resetting Windows Store cache >> "%logFile%"

wsreset.exe
echo.
echo  %GREEN%Operation Completed: Windows Store cache reset command executed.%RESET%
echo.
pause
goto :systemRepairMenu

:safetyScanner
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%MICROSOFT SAFETY SCANNER (MSERT)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% On-demand malware and antivirus scanner using Microsoft Defender
echo                 security intelligence definitions.
echo   %GREY%Command(s)  :%RESET% %CYAN%safetyscanner.exe%RESET%
echo                 %GREY%^(If missing: %CYAN%winget install --id "Microsoft.SafetyScanner" --accept-package-agreements --accept-source-agreements%GREY%^)%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.

:: Refresh PATH so that safetyscanner is discoverable if already installed
set "LOCAL_APPS=%LOCALAPPDATA%\Microsoft\WindowsApps"
set "USER_APPS=%USERPROFILE%\AppData\Local\Microsoft\WindowsApps"
set "WINGET_LINKS=%LOCALAPPDATA%\Microsoft\WinGet\Links"
echo !PATH! | findstr /i "!LOCAL_APPS!" >nul 2>&1 || set "PATH=!PATH!;!LOCAL_APPS!"
echo !PATH! | findstr /i "!USER_APPS!" >nul 2>&1 || set "PATH=!PATH!;!USER_APPS!"
echo !PATH! | findstr /i "!WINGET_LINKS!" >nul 2>&1 || set "PATH=!PATH!;!WINGET_LINKS!"

:: Check if safetyscanner.exe is available in the path
where safetyscanner.exe >nul 2>&1
if !errorlevel! equ 0 (
    echo  Microsoft Safety Scanner is currently installed/available.
    echo.
    choice /c YN /n /m " Execute 'safetyscanner.exe' to launch a malware scan? [Y/N]: "
    if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
    
    echo.
    echo  Launching Microsoft Safety Scanner...
    echo %date% %time%: Running Microsoft Safety Scanner >> "%logFile%"
    start "" safetyscanner.exe
    goto :systemRepairMenu
) else (
    echo  Microsoft Safety Scanner is NOT installed or available in the system PATH.
    echo.
    choice /c YN /n /m " Execute Winget command to download and install Microsoft Safety Scanner? [Y/N]: "
    if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
    
    echo.
    echo  Installing Microsoft Safety Scanner...
    echo %date% %time%: Installing Microsoft.SafetyScanner >> "%logFile%"
    
    if exist "%temp%\safety_scanner_install.log" (
        del /f /q "%temp%\safety_scanner_install.log" >nul 2>&1
        if exist "%temp%\safety_scanner_install.log" rmdir /s /q "%temp%\safety_scanner_install.log" >nul 2>&1
    )
    call winget install --id "Microsoft.SafetyScanner" --accept-package-agreements --accept-source-agreements > "%temp%\safety_scanner_install.log" 2>&1
    set "installErr=!errorlevel!"
    
    if !installErr! neq 0 (
        if exist "%temp%\safety_scanner_install.log" if not exist "%temp%\safety_scanner_install.log\*" (
            type "%temp%\safety_scanner_install.log" 2>nul
        )
        echo.
        echo  %RED%Error: Installation of Microsoft Safety Scanner failed with exit code !installErr!.%RESET%
        echo %date% %time%: Installation of Microsoft.SafetyScanner failed with exit code !installErr!. >> "%logFile%"
        if exist "%temp%\safety_scanner_install.log" (
            del /f /q "%temp%\safety_scanner_install.log" >nul 2>&1
            if exist "%temp%\safety_scanner_install.log" rmdir /s /q "%temp%\safety_scanner_install.log" >nul 2>&1
        )
        pause
        goto :systemRepairMenu
    )
    if exist "%temp%\safety_scanner_install.log" (
        del /f /q "%temp%\safety_scanner_install.log" >nul 2>&1
        if exist "%temp%\safety_scanner_install.log" rmdir /s /q "%temp%\safety_scanner_install.log" >nul 2>&1
    )
    
    echo  %GREEN%Installation completed successfully!%RESET%
    echo.
    
    :: Refresh PATH again so that safetyscanner is immediately discoverable
    echo !PATH! | findstr /i "!LOCAL_APPS!" >nul 2>&1 || set "PATH=!PATH!;!LOCAL_APPS!"
    echo !PATH! | findstr /i "!USER_APPS!" >nul 2>&1 || set "PATH=!PATH!;!USER_APPS!"
    echo !PATH! | findstr /i "!WINGET_LINKS!" >nul 2>&1 || set "PATH=!PATH!;!WINGET_LINKS!"
    
    choice /c YN /n /m " Execute 'safetyscanner.exe' to launch a malware scan now? [Y/N]: "
    if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
    
    echo.
    echo  Launching Microsoft Safety Scanner...
    echo %date% %time%: Running Microsoft Safety Scanner >> "%logFile%"
    start "" safetyscanner.exe
    goto :systemRepairMenu
)

:healAppDataAcl
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%REPAIR USER APPDATA PERMISSIONS AND SANDBOX ACLS%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Restores user ownership ^(!TrueUser!^) on hijacked %LOCALAPPDATA%
echo                 folders and grants ALL APPLICATION PACKAGES sandbox read/execute ACLs.
echo   %GREY%Command(s)  :%RESET% %CYAN%icacls "C:\Users\!TrueUser!\AppData\Local" /grant "*S-1-15-2-1:(OI)(CI)(RX)" /C /Q%RESET%
echo                 %CYAN%takeown /F "^<Folder^>" /R /D Y%RESET%
echo                 %CYAN%icacls "^<Folder^>" /setowner "!TrueUser!" /T /C /Q%RESET%
echo                 %CYAN%icacls "^<Folder^>" /reset /T /C /Q%RESET%
echo                 %CYAN%icacls "^<Folder^>" /grant "*S-1-15-2-1:(OI)(CI)(RX)" /T /C /Q%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges. Please re-run as administrator ^(or press [E] in menu^).%RESET%
    echo.
    pause
    goto :systemRepairMenu
)
echo.
choice /c YN /n /m " Execute AppData ACL and ownership repair commands? [Y/N]: "
if errorlevel 2 goto :systemRepairMenu
set /a sessRepairs+=1
echo.
echo  %YELLOW%Scanning and repairing user AppData permissions for active user: %WHITE%!TrueUser!%RESET%...
echo.
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('heal-appdata-acl', 'verbose', $null)" <nul
echo.
echo %date% %time%: Performed User AppData Permissions and Sandbox ACLs repair. >> "%logFile%"
pause
goto :systemRepairMenu

:networkRepairMenu
if not "!netStatusLoaded!"=="1" call :getNetworkStatus
cls
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%NETWORK AND CONNECTIVITY RECOVERY%RESET%
echo %BLUE%--- %CYAN%::: NETWORK STATUS :::%BLUE% -----------------------------------------------------%RESET%
echo   %GREY%Adapter  :%RESET% %WHITE%!netAdapter!%RESET% ^(!netLink!^)  %GREY%^|%RESET%  %GREY%DHCP:%RESET% !netDhcp!  %GREY%^|%RESET%  %GREY%MAC:%RESET% %WHITE%!netMac!%RESET%
echo   %GREY%NIC Card :%RESET% %WHITE%!netNicName!%RESET% ^(%GREY%Driver:%RESET% %WHITE%!netNicDriver!%RESET%^)
echo   %GREY%IPv4     :%RESET% %WHITE%!netIPv4!%RESET%  %GREY%^|%RESET%  %GREY%Gateway:%RESET% %WHITE%!netGwDisplay!%RESET%
echo   %GREY%Public   :%RESET% %WHITE%!netPublic!%RESET%
echo   %GREY%DNS      :%RESET% %WHITE%!netDns!%RESET%  %GREY%^|%RESET%  %GREY%Upstream:%RESET% %WHITE%!netUpstream!%RESET%
echo   %GREY%IPv6     :%RESET% !netIPv6!  %GREY%^|%RESET%  %GREY%Routing:%RESET% !netPrio!
echo   %GREY%Status   :%RESET% %GREY%Internet:%RESET% !netInet!  %GREY%^|%RESET%  %GREY%DNS:%RESET% !netDnsOk!
echo %BLUE%--- %CYAN%::: ACTIONABLE RECOVERIES :::%BLUE% ----------------------------------------------%RESET%
echo   %PURPLE%[1]%RESET% %WHITE%Reset Windows Sockets (Winsock) Catalog%RESET%  %GREY%- Command: %CYAN%netsh winsock reset%RESET%
echo   %PURPLE%[2]%RESET% %WHITE%Reset TCP/IP Network Stack Settings%RESET%      %GREY%- Command: %CYAN%netsh int ip reset%RESET%
echo   %PURPLE%[3]%RESET% %WHITE%Clear Domain Name System (DNS) Cache%RESET%     %GREY%- Command: %CYAN%ipconfig /flushdns%RESET%
echo   %PURPLE%[4]%RESET% %WHITE%Release and Renew Active DHCP Lease%RESET%      %GREY%- Command: %CYAN%ipconfig /renew%RESET%
echo   %PURPLE%[5]%RESET% %WHITE%Run Cumulative Network Recovery Protocol%RESET% %GREY%- Runs all 4 commands in sequence%RESET%
echo   %PURPLE%[6]%RESET% %WHITE%Manage IPv4 / IPv6 Routing Priority%RESET%    %GREY%- Fix slow IPv6 download speeds%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo   %PURPLE%[R]%RESET% %WHITE%Refresh Network Status%RESET%                 %PURPLE%[0]%RESET% %WHITE%Return to Repair Menu ^([ENTER]^)%RESET%
echo %BLUE%================================================================================%RESET%

set "choice="
set /p "choice= Selection: "
if not defined choice goto :exitNetworkMenu
if "!choice!"=="0" goto :exitNetworkMenu
if /i "!choice!"=="R" (
    set "netStatusLoaded="
    goto :networkRepairMenu
)
if "!choice!"=="6" goto :networkRoutingMenu
if "!choice!"=="5" goto :runAllNetwork
if "!choice!"=="4" goto :renewIP
if "!choice!"=="3" goto :flushDNS
if "!choice!"=="2" goto :ipReset
if "!choice!"=="1" goto :winsockReset

goto :networkRepairMenu

:getNetworkStatus
set "netAdapter=Unknown"
set "netLink=N/A"
set "netNicName=Unknown"
set "netNicDriver=Unknown"
set "netMac=Unknown"
set "netDhcp=%GREY%Unknown%RESET%"
set "netIPv4=None"
set "netGw=None"
set "netGwHost="
set "netGwDisplay=None"
set "netPubIp="
set "netPubLoc="
set "netPublic=%GREY%Unavailable%RESET%"
set "netDns=None"
set "netUpDns="
set "netIsp="
set "netUpstream=Unknown"
set "netIPv6=%GREY%Unknown%RESET%"
set "netPrio=%GREY%Unknown%RESET%"
set "netPrioRaw=Unknown"
set "netPrioCode=Unknown"
set "netInet=%RED%Unreachable%RESET%"
set "netDnsOk=%RED%Failed%RESET%"
set "tempNetStatus=%temp%\netstatus_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('net-status', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempNetStatus%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" 2>nul <nul
if exist "%tempNetStatus%" (
    for /f "usebackq tokens=1* delims==" %%a in ("%tempNetStatus%") do (
        if "%%a"=="NetAdapter" set "netAdapter=%%b"
        if "%%a"=="NetLink" set "netLink=%%b"
        if "%%a"=="NetNicName" set "netNicName=%%b"
        if "%%a"=="NetNicDriver" set "netNicDriver=%%b"
        if "%%a"=="NetMac" set "netMac=%%b"
        if "%%a"=="NetDhcp" (
            if "%%b"=="Enabled" (set "netDhcp=%GREEN%Enabled%RESET%") else if "%%b"=="Static" (set "netDhcp=%CYAN%Static%RESET%") else (set "netDhcp=%GREY%%%b%RESET%")
        )
        if "%%a"=="NetIPv4" set "netIPv4=%%b"
        if "%%a"=="NetGw" set "netGw=%%b"
        if "%%a"=="NetGwHost" set "netGwHost=%%b"
        if "%%a"=="NetPubIp" set "netPubIp=%%b"
        if "%%a"=="NetPubLoc" set "netPubLoc=%%b"
        if "%%a"=="NetDns" set "netDns=%%b"
        if "%%a"=="NetUpDns" set "netUpDns=%%b"
        if "%%a"=="NetIsp" set "netIsp=%%b"
        if "%%a"=="NetIPv6" (
            if "%%b"=="Global Active" (set "netIPv6=%CYAN%Global Active%RESET%") else if "%%b"=="Link-Local Only" (set "netIPv6=%GREY%Link-Local Only%RESET%") else (set "netIPv6=%GREY%%%b%RESET%")
        )
        if "%%a"=="NetPrioCode" set "netPrioCode=%%b"
        if "%%a"=="NetPrioState" set "netPrioRaw=%%b"
        if "%%a"=="NetInet" (
            echo %%b | findstr /i "Reachable" >nul 2>&1
            if !errorlevel! equ 0 (set "netInet=%GREEN%%%b%RESET%") else (set "netInet=%RED%%%b%RESET%")
        )
        if "%%a"=="NetDnsOk" (
            if "%%b"=="OK" (set "netDnsOk=%GREEN%OK%RESET%") else (set "netDnsOk=%RED%%%b%RESET%")
        )
    )
    del "%tempNetStatus%" >nul 2>&1
)
set "netGwDisplay=!netGw!"
if defined netGwHost if not "!netGwHost!"=="" set "netGwDisplay=!netGw! ^(!netGwHost!^)"
if defined netPubIp if not "!netPubIp!"=="" (
    if defined netPubLoc if not "!netPubLoc!"=="" (
        set "netPublic=!netPubIp! %GREY%^(!netPubLoc!^)%RESET%"
    ) else (
        set "netPublic=!netPubIp!"
    )
)
set "netUpstream=%GREY%Unavailable%RESET%"
if defined netUpDns if not "!netUpDns!"=="" (
    if defined netIsp if not "!netIsp!"=="" (
        set "netUpstream=!netUpDns! %GREY%^(!netIsp!^)%RESET%"
    ) else (
        set "netUpstream=!netUpDns!"
    )
)
if "!netPrioRaw!"=="IPv4" (
    set "netPrio=%GREEN%IPv4 Preferred%RESET% %GREY%^(!netPrioCode!^)%RESET%"
) else if "!netPrioRaw!"=="Default" (
    set "netPrio=%YELLOW%IPv6 Preferred [Default]%RESET% %GREY%^(!netPrioCode!^)%RESET%"
) else (
    set "netPrio=%GREY%Default ^(!netPrioCode!^)%RESET%"
)
set "netStatusLoaded=1"
exit /b 0

:exitNetworkMenu
ping -n 1 8.8.8.8 >nul 2>&1
if %errorlevel% equ 0 (
    set "isOnline=%GREEN%Online%RESET%"
) else (
    set "isOnline=%RED%Offline%RESET%"
)
for %%v in (netStatusLoaded netAdapter netLink netNicName netNicDriver netMac netDhcp netIPv4 netGw netGwHost netGwDisplay netPubIp netPubLoc netPublic netDns netUpDns netIsp netUpstream netIPv6 netPrio netPrioRaw netPrioCode netInet netDnsOk tempNetStatus) do set "%%v="
goto :systemRepairMenu

:winsockReset
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RESETTING WINDOWS SOCKETS (WINSOCK) CATALOG%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Resets the Winsock catalog to clean default settings to resolve
echo                 socket-level network and LSP corruption errors.
echo   %GREY%Command     :%RESET% %CYAN%netsh winsock reset%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges.%RESET%
    echo.
    pause
    goto :networkRepairMenu
)
echo.
choice /c YN /n /m " Execute 'netsh winsock reset' now? [Y/N]: "
if errorlevel 2 goto :networkRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running netsh winsock reset >> "%logFile%"

netsh winsock reset
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: Winsock reset completed. A restart might be required.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: Winsock reset failed (Code: %err%).%RESET%

echo.
set "netStatusLoaded="
pause
goto :networkRepairMenu

:ipReset
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RESETTING TCP/IP NETWORK STACK SETTINGS%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Rewrites key registry keys used by the Internet Protocol ^(TCP/IP^)
echo                 stack to restore clean default network adapter settings.
echo   %GREY%Command     :%RESET% %CYAN%netsh int ip reset%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges.%RESET%
    echo.
    pause
    goto :networkRepairMenu
)
echo.
choice /c YN /n /m " Execute 'netsh int ip reset' now? [Y/N]: "
if errorlevel 2 goto :networkRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running netsh int ip reset >> "%logFile%"

netsh int ip reset
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: TCP/IP reset completed. A restart might be required.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: TCP/IP reset failed (Code: %err%).%RESET%

echo.
set "netStatusLoaded="
pause
goto :networkRepairMenu

:flushDNS
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%CLEARING DOMAIN NAME SYSTEM (DNS) CACHE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Purges the local DNS resolver cache so Windows fetches fresh IP
echo                 records for domains.
echo   %GREY%Command     :%RESET% %CYAN%ipconfig /flushdns%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Execute 'ipconfig /flushdns' now? [Y/N]: "
if errorlevel 2 goto :networkRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running ipconfig /flushdns >> "%logFile%"

ipconfig /flushdns
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: DNS cache flushed successfully.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: DNS flush failed (Code: %err%).%RESET%

echo.
set "netStatusLoaded="
pause
goto :networkRepairMenu

:renewIP
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RELEASING AND RENEWING DHCP IP LEASE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Refreshes DHCP leases and re-registers IPv4 addresses on all
echo                 active network adapters.
echo   %GREY%Command     :%RESET% %CYAN%ipconfig /renew%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Execute 'ipconfig /renew' now? [Y/N]: "
if errorlevel 2 goto :networkRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running ipconfig /renew >> "%logFile%"

ipconfig /renew
set "err=%errorlevel%"

echo.
if %err% equ 0 echo  %GREEN%Operation Completed: IP address renewal command executed.%RESET%
if %err% neq 0 echo  %RED%Operation Completed: IP renewal failed (Code: %err%).%RESET%

echo.
set "netStatusLoaded="
pause
goto :networkRepairMenu

:runAllNetwork
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%RUNNING CUMULATIVE NETWORK RECOVERY PROTOCOL%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Description :%RESET% Executes all four network recovery tools sequentially to reset
echo                 sockets, TCP/IP stack, DNS resolver cache, and DHCP leases.
echo   %GREY%Command(s)  :%RESET% %CYAN%1. netsh winsock reset%RESET%
echo                 %CYAN%2. netsh int ip reset%RESET%
echo                 %CYAN%3. ipconfig /flushdns%RESET%
echo                 %CYAN%4. ipconfig /renew%RESET%
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
if "%isAdminRaw%"=="No" (
    echo.
    echo  %YELLOW%This action requires administrator privileges.%RESET%
    echo.
    pause
    goto :networkRepairMenu
)
echo.
choice /c YN /n /m " Execute all 4 network recovery commands now? [Y/N]: "
if errorlevel 2 goto :networkRepairMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running all network repairs >> "%logFile%"
set "netErr=0"
echo  1/4: Resetting Winsock...
netsh winsock reset >nul
if !errorlevel! neq 0 set "netErr=1"
echo  2/4: Resetting TCP/IP...
netsh int ip reset >nul
if !errorlevel! neq 0 set "netErr=1"
echo  3/4: Flushing DNS...
ipconfig /flushdns >nul
if !errorlevel! neq 0 set "netErr=1"
echo  4/4: Renewing IP...
ipconfig /renew >nul
if !errorlevel! neq 0 set "netErr=1"
echo.
if "!netErr!"=="0" (
    echo  %GREEN%Operation Completed: All network repairs completed successfully.%RESET%
    echo %date% %time%: Cumulative network repairs completed successfully. >> "%logFile%"
) else (
    echo  %YELLOW%Operation Completed: Network repairs finished, but one or more steps reported a warning.%RESET%
    echo %date% %time%: Cumulative network repairs finished with warnings. >> "%logFile%"
)
echo.
set "netStatusLoaded="
pause
goto :networkRepairMenu

:networkRoutingMenu
call :getNetworkStatus
cls
echo %BLUE%================================================================================%RESET%
echo   %PURPLE%IPv4 / IPv6 ROUTING PRIORITY ^(PREFIX POLICY^)%RESET%
echo %BLUE%--- %CYAN%::: OVERVIEW :::%BLUE% -----------------------------------------------------------%RESET%
echo   %WHITE%Many download servers ^(used by NVIDIA App, Steam, and app updaters^) default%RESET%
echo   %WHITE%to IPv6 when available, which can be slow or throttled on some ISPs.%RESET%
echo   %WHITE%Setting ::ffff:0:0/96 precedence to 60 ^(label 4^) puts IPv4 first while%RESET%
echo   %WHITE%keeping IPv6 active as a fallback ^(no system restart required^).%RESET%
echo %BLUE%--- %CYAN%::: CURRENT PREFIX POLICY :::%BLUE% ------------------------------------------------%RESET%
echo   %GREY%IPv4-Mapped Prefix ^(::ffff:0:0/96^) :%RESET% !netPrio!
echo   %GREY%IPv6 Connectivity                  :%RESET% !netIPv6!
echo %BLUE%--- %CYAN%::: CHOOSE ACTION :::%BLUE% --------------------------------------------------------%RESET%
echo   %PURPLE%[1]%RESET% %WHITE%Prioritize IPv4 over IPv6%RESET%    %GREY%- Set ::ffff:0:0/96 to 60 / Label 4%RESET%
echo   %PURPLE%[2]%RESET% %WHITE%Restore Windows Default%RESET%      %GREY%- Set ::ffff:0:0/96 to 35 / Label 4%RESET%
echo   %PURPLE%[3]%RESET% %WHITE%Inspect Prefix Policy Table%RESET%  %GREY%- netsh interface ipv6 show prefixpolicies%RESET%
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo   %PURPLE%[0]%RESET% %WHITE%Return to Network Recovery Menu ^([ENTER]^)%RESET%
echo %BLUE%================================================================================%RESET%

set "rtChoice="
set /p "rtChoice= Selection: "
if not defined rtChoice goto :networkRepairMenu
set "rtChoice=!rtChoice: =!"
if "!rtChoice!"=="" goto :networkRepairMenu
if "!rtChoice!"=="0" goto :networkRepairMenu
if "!rtChoice!"=="1" goto :setIPv4Priority
if "!rtChoice!"=="2" goto :setIPv6Default
if "!rtChoice!"=="3" goto :inspectPrefixPolicies
goto :networkRoutingMenu

:setIPv4Priority
set "targetPrefixMode=ipv4"
set "targetPrefixLabel=Prioritize IPv4 over IPv6 (60 / Label 4)"
set "targetPrefixCmd=netsh interface ipv6 set prefixpolicy ::ffff:0:0/96 60 4"
goto :applyPrefixPolicy

:setIPv6Default
set "targetPrefixMode=default"
set "targetPrefixLabel=Restore Windows Default (35 / Label 4)"
set "targetPrefixCmd=netsh interface ipv6 set prefixpolicy ::ffff:0:0/96 35 4"
goto :applyPrefixPolicy

:applyPrefixPolicy
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%APPLYING IPv4 / IPv6 PREFIX POLICY%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo   %GREY%Action  :%RESET% %WHITE%!targetPrefixLabel!%RESET%
echo   %GREY%Command :%RESET% %CYAN%!targetPrefixCmd!%RESET%
if "!isAdminRaw!"=="No" (
    echo   %GREY%Note    :%RESET% %YELLOW%A UAC prompt will request Administrator approval for netsh.%RESET%
)
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo.
choice /c YN /n /m " Execute this prefix policy change now? [Y/N]: "
if errorlevel 2 goto :networkRoutingMenu
set /a sessRepairs+=1
echo.
echo %date% %time%: Running !targetPrefixCmd! >> "%logFile%"
set "prefixResult=FAILED"
for /f "delims=" %%r in ('powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('net-prefix-set', '!targetPrefixMode!', $null)" 2^>nul ^<nul') do set "prefixResult=%%r"

if "!prefixResult!"=="OK" (
    echo  %GREEN%Operation Completed: Prefix policy updated successfully ^(no reboot required^).%RESET%
    echo  %YELLOW%Reminder: Please restart any affected applications ^(e.g. NVIDIA App, browsers,%RESET%
    echo  %YELLOW%or download clients^) so the new routing priority takes effect.%RESET%
    echo %date% %time%: Prefix policy updated: !targetPrefixMode!. >> "%logFile%"
    set "netStatusLoaded="
) else if "!prefixResult!"=="CANCELLED" (
    echo  %YELLOW%UAC elevation was cancelled. No changes were made.%RESET%
    echo %date% %time%: Prefix policy change cancelled at UAC prompt. >> "%logFile%"
) else (
    echo  %RED%Operation Failed: Could not update prefix policy ^(!prefixResult!^).%RESET%
    echo %date% %time%: Prefix policy update failed: !prefixResult!. >> "%logFile%"
)
echo.
pause
goto :networkRoutingMenu

:inspectPrefixPolicies
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%FULL IPv6 PREFIX POLICY TABLE%RESET%
echo %BLUE%================================================================================%RESET%
echo.
netsh interface ipv6 show prefixpolicies
echo.
echo %BLUE%--------------------------------------------------------------------------------%RESET%
echo  %GREY%Higher precedence = higher priority. ::ffff:0:0/96 controls IPv4-mapped routing.%RESET%
echo.
pause
goto :networkRoutingMenu

:installWinget
cls
echo %BLUE%================================================================================%RESET%
echo   %WHITE%INSTALLING WINDOWS PACKAGE MANAGER (WINGET)%RESET%
echo %BLUE%================================================================================%RESET%
echo.
echo  Attempting to download and install Winget from official GitHub releases...
echo  This may take a moment.
echo.

powershell -NoProfile -ExecutionPolicy Bypass -Command "$text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $sb.Invoke('installwinget', $null, $null)" <nul
if %errorlevel% equ 0 goto :postInstallCheck

echo.
echo  %YELLOW%GitHub installation failed. Attempting fallback method (ms-appinstaller)...%RESET%
echo.

:: Attempt 2: ms-appinstaller protocol
start "" "ms-appinstaller:?source=https://aka.ms/getwinget"
echo  Opening app installer... please follow any on-screen prompts.
echo  Waiting for you to complete the installation...
pause

:postInstallCheck
:: echo [DEBUG] Entered label: postInstallCheck (Line 802)
echo.
echo  Verifying installation...
:: Refresh PATH to include newly installed Winget
set "PATH=%PATH%;%LOCALAPPDATA%\Microsoft\WindowsApps;%USERPROFILE%\AppData\Local\Microsoft\WindowsApps"
winget --version >nul 2>&1
if %errorlevel% equ 0 (
    echo  %GREEN%Winget is now installed and functional!%RESET%
    echo.
    echo %date% %time%: Winget was successfully installed. >> "%logFile%"
    pause
    goto :mainMenu
) else (
    echo  %RED%Error: Winget installation could not be verified.%RESET%
    echo  Please try installing it manually from:
    echo  https://github.com/microsoft/winget-cli/releases
    echo.
    echo %date% %time%: Winget installation failed. >> "%logFile%"
    pause
    goto :exitScript
)

:getOutdatedList
echo.
if "!includeUnknownVer!"=="1" (
    echo  Fetching outdated packages ^(including unknown versions^)...
) else (
    echo  Fetching outdated packages...
)
set "pkgCount=0"
set "tempOutdated=%temp%\outdated_%random%.txt"
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; $text = [System.IO.File]::ReadAllText(\"%~f0\"); $sb = [scriptblock]::Create( ($text -split (':: PS' + '_SCRIPT'))[1] ); $res = $sb.Invoke('outdated', $null, $null); if ($null -eq $res) { $res = @() }; [System.IO.File]::WriteAllLines(\"%tempOutdated%\", [string[]]$res, [System.Text.UTF8Encoding]::new($false))" <nul

set "firstLine="
if exist "%tempOutdated%" set /p "firstLine=" < "%tempOutdated%"
if "!firstLine:~0,6!"=="ERROR:" (
    set "outdatedErr=!firstLine:~6!"
    del "%tempOutdated%" >nul 2>&1
    cmd /c "exit /b 1"
    exit /b 1
)

for /f "usebackq tokens=1,2,3,4,5 delims=|" %%a in ("%tempOutdated%") do (
    set /a pkgCount+=1
    set "pkgName[!pkgCount!]=%%a"
    set "pkgId[!pkgCount!]=%%b"
    set "pkgVer[!pkgCount!]=%%c"
    set "pkgNew[!pkgCount!]=%%d"
    set "pkgScope[!pkgCount!]=%%e"
)
del "%tempOutdated%" >nul 2>&1
cmd /c "exit /b 0"
exit /b 0

:: PS_SCRIPT
param($action, $query, $byPublisher)

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$loggedUser = $null
try { $loggedUser = (Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue).UserName } catch {}
if (-not $loggedUser) {
    try { $loggedUser = Get-Process -Name explorer -IncludeUserName -ErrorAction SilentlyContinue | Select-Object -ExpandProperty UserName -Unique | Select-Object -First 1 } catch {}
}
$trueUser = if ($loggedUser) { $loggedUser -replace '.*\\', '' } else { $env:USERNAME }

$wingetPath = "winget"
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    $userAppsPath = "C:\Users\$trueUser\AppData\Local\Microsoft\WindowsApps"
    $localAppsPath = if ($env:LOCALAPPDATA) { "$env:LOCALAPPDATA\Microsoft\WindowsApps" } else { "C:\Users\$trueUser\AppData\Local\Microsoft\WindowsApps" }
    $candidates = @(
        "$userAppsPath\winget.exe",
        "$localAppsPath\winget.exe",
        "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe"
    )
    foreach ($c in $candidates) {
        try {
            $resolved = Resolve-Path $c -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Path
            if ($resolved -and (Test-Path $resolved[0])) {
                $wingetPath = $resolved[0]
                break
            }
        } catch {}
    }
}

if ($action -eq 'sysinfo') {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    $OS = $null; $CPU = $null; $RAM = $null; $CS = $null; $Board = $null; $BIOS = $null
    try { $OS = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue } catch {}
    try { $CPU = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue | Select-Object -First 1 } catch {}
    try { $RAM = Get-CimInstance Win32_PhysicalMemory -ErrorAction SilentlyContinue } catch {}
    try { $CS = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue } catch {}
    try { $Board = Get-CimInstance Win32_BaseBoard -ErrorAction SilentlyContinue } catch {}
    try { $BIOS = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue } catch {}
    
    $gpuCandidates = @()
    try {
        Get-ChildItem 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e968-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
            try {
                $props = Get-ItemProperty $_.PSPath -ErrorAction Stop
                if ($props -and $props.DriverDesc -and $props.DriverDesc -notmatch 'Microsoft Basic Display|Remote|RDP|Virtual') {
                    $vramBytes = 0
                    if ($props.'HardwareInformation.qwMemorySize' -gt 0) { $vramBytes = [int64]$props.'HardwareInformation.qwMemorySize' }
                    elseif ($props.'HardwareInformation.MemorySize') {
                        $ms = $props.'HardwareInformation.MemorySize'
                        if ($ms -is [byte[]] -and $ms.Length -ge 4) { $vramBytes = [int64][BitConverter]::ToUInt32($ms, 0) }
                        elseif ($ms -is [int] -or $ms -is [int64] -or $ms -is [uint32]) { $vramBytes = [int64]$ms }
                    }
                    $gpuCandidates += [PSCustomObject]@{ Props = $props; Vram = $vramBytes }
                }
            } catch {}
        }
    } catch {}
    $bestGpu = $gpuCandidates | Sort-Object Vram -Descending | Select-Object -First 1
    $GPU = if ($bestGpu) { $bestGpu.Props } else { $null }
    $OSVersion = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).DisplayVersion
    
    $ramAmount = if ($CS) { [math]::Round($CS.TotalPhysicalMemory / 1GB, 2) } else { 'Unknown' }
    $firstRam = if ($RAM) { $RAM | Select-Object -First 1 } else { $null }
    $rawMfg = if ($firstRam -and $firstRam.Manufacturer) { $firstRam.Manufacturer.Trim() } else { '' }
    $mfgMap = @{
        '0198' = 'Kingston'; '029E' = 'Corsair'; '04CD' = 'G.Skill';
        '00CE' = 'Samsung'; '00AD' = 'SK Hynix'; '014F' = 'Crucial';
        '059B' = 'Crucial'; '0420' = 'Kingston'; '0722' = 'TeamGroup'
    }
    $ramManufacturer = if ($mfgMap.ContainsKey($rawMfg)) { $mfgMap[$rawMfg] } elseif ($rawMfg -and $rawMfg -ne 'Unknown' -and $rawMfg -notmatch '^0x[0-9a-fA-F]+$') { $rawMfg } else { '' }
    $ramPart = if ($firstRam -and $firstRam.PartNumber) { ($firstRam.PartNumber -replace '[\x00-\x1F\x7F]', '').Trim() } else { '' }
    if ($ramPart -eq 'Unknown' -or $ramPart -eq '00000000' -or $ramPart -eq 'None') { $ramPart = '' }

    $baseSpeed = if ($firstRam -and $firstRam.Speed) { [int]$firstRam.Speed } else { 0 }
    $detectedXmp = 0
    if ($ramPart) {
        if ($ramPart -match 'K[FVR]5(\d{2})') { $detectedXmp = [int]($matches[1] + '00') }
        elseif ($ramPart -match 'K[FVR]4(\d{2})') { $detectedXmp = [int]($matches[1] + '00') }
        elseif ($ramPart -match 'CM[A-Z0-9]+?(\d{4})C\d+') { $detectedXmp = [int]$matches[1] }
        elseif ($ramPart -match 'F[45]-(\d{4})') { $detectedXmp = [int]$matches[1] }
        elseif ($ramPart -match 'C[PT]\d+G(\d{2})C' -or $ramPart -match 'BL\w*?G(\d{2})C') { $detectedXmp = [int]($matches[1] + '00') }
        elseif ($ramPart -match '\b(2[1469]33|2400|2666|2933|3[026]00|4[048]00|5[26]00|6[04]00|6800|7[26]00|8000|8400)\b') { $detectedXmp = [int]$matches[1] }
    }

    $ramRatedVal = if ($detectedXmp -gt 0) { $detectedXmp } elseif ($baseSpeed -gt 0) { $baseSpeed } else { 'Unknown' }
    $ramRated = [string]$ramRatedVal
    $ramRunning = if ($firstRam -and $firstRam.ConfiguredClockSpeed) { [string]$firstRam.ConfiguredClockSpeed } else { 'Unknown' }
    if (-not $ramRunning) { $ramRunning = 'Unknown' }
    
    $ramType = 'Unknown'
    if ($RAM) {
        $firstRam = $RAM | Select-Object -First 1
        $smbiosType = if ($firstRam.SMBIOSMemoryType) { [int]$firstRam.SMBIOSMemoryType } else { 0 }
        if ($smbiosType -and $smbiosType -ne 0) {
            $map = @{
                20 = 'DDR'
                21 = 'DDR2'
                22 = 'DDR2 FB-DIMM'
                24 = 'DDR3'
                25 = 'FBD2'
                26 = 'DDR4'
                27 = 'LPDDR'
                28 = 'LPDDR2'
                29 = 'LPDDR3'
                30 = 'LPDDR4'
                31 = 'Logical DDR4'
                32 = 'HBM'
                33 = 'HBM2'
                34 = 'DDR5'
                35 = 'LPDDR5'
            }
            if ($map.ContainsKey($smbiosType)) { $ramType = $map[$smbiosType] }
            else { $ramType = "Type $smbiosType" }
        } else {
            $legacyType = if ($firstRam.MemoryType) { [int]$firstRam.MemoryType } else { 0 }
            if ($legacyType -and $legacyType -ne 0) {
                $map = @{
                    20 = 'DDR'
                    21 = 'DDR2'
                    22 = 'DDR2 FB-DIMM'
                    24 = 'DDR3'
                }
                if ($map.ContainsKey($legacyType)) { $ramType = $map[$legacyType] }
            }
        }
    }
    
    $Disp = $null
    try { $Disp = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue | Where-Object { $_.Name -notmatch 'Microsoft Basic Display|Remote|RDP' } | Select-Object -First 1 } catch {}
    $vramVal = if ($bestGpu -and $bestGpu.Vram -gt 0) { $bestGpu.Vram } elseif ($Disp -and $Disp.AdapterRAM -gt 0) { [int64]$Disp.AdapterRAM } else { 0 }
    $gpuVRAM = if ($vramVal -gt 0) { [math]::Round($vramVal / 1GB, 2) } else { 0 }
    $gpuName = if ($GPU -and $GPU.DriverDesc) { $GPU.DriverDesc } elseif ($Disp -and $Disp.Name) { $Disp.Name } else { 'Unknown' }
    $gpuDriver = 'Unknown'
    if ($GPU -and $GPU.DriverVersion) {
        $rawVer = $GPU.DriverVersion
        $provider = if ($GPU.ProviderName) { $GPU.ProviderName } else { '' }
        $desc = if ($GPU.DriverDesc) { $GPU.DriverDesc } else { '' }
        $friendlyVer = $rawVer
        if ($provider -like '*NVIDIA*' -or $desc -like '*NVIDIA*') {
            $cleanVer = $rawVer -replace '\.'
            if ($cleanVer.Length -ge 5) {
                $last5 = $cleanVer.Substring($cleanVer.Length - 5)
                if ($last5 -match '^\d+$') {
                    $friendlyVer = $last5.Insert(3, '.')
                }
            }
        }
        elseif ($provider -like '*Intel*' -or $desc -like '*Intel*') {
            $parts = $rawVer -split '\.'
            if ($parts.Length -ge 2) {
                $friendlyVer = $parts[-2] + '.' + $parts[-1]
            }
        }
        elseif ($provider -like '*AMD*' -or $provider -like '*Advanced Micro Devices*' -or $desc -like '*AMD*' -or $desc -like '*Radeon*') {
            if (Get-Member -InputObject $GPU -Name 'ReleaseVersion') {
                $friendlyVer = $GPU.ReleaseVersion
            } else {
                $amdCN = Get-ItemProperty -Path 'HKLM:\SOFTWARE\AMD\CN' -ErrorAction SilentlyContinue
                if ($amdCN -and $amdCN.DriverVersion) {
                    $friendlyVer = $amdCN.DriverVersion
                } else {
                    $parts = $rawVer -split '\.'
                    if ($parts.Length -ge 2) {
                        $friendlyVer = $parts[-2] + '.' + $parts[-1]
                    }
                }
            }
        }
        if ($friendlyVer -ne $rawVer) {
            $gpuDriver = "$friendlyVer ($rawVer) (" + $GPU.DriverDate + ")"
        } else {
            $gpuDriver = "$rawVer (" + $GPU.DriverDate + ")"
        }
    } elseif ($Disp -and $Disp.DriverVersion) {
        $dDate = if ($Disp.DriverDate) { try { $Disp.DriverDate.ToString('MM-dd-yyyy') } catch { 'Unknown' } } else { 'Unknown' }
        $gpuDriver = "$($Disp.DriverVersion) ($dDate)"
    }
    
    $sysDrive = if ($env:SystemDrive) { $env:SystemDrive } else { 'C:' }
    $disk = $null
    try { $disk = Get-CimInstance Win32_LogicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DeviceID -eq $sysDrive } } catch {}
    $diskInfo = if ($disk -and $disk.Size -and $disk.Size -gt 0) { [string][math]::Round($disk.FreeSpace/1GB,1) + ' GB free / ' + [string][math]::Round($disk.Size/1GB,1) + ' GB (' + [string][math]::Round(($disk.FreeSpace/$disk.Size)*100,1) + '% free)' } else { 'Unknown' }
    
    $uptimeStr = 'Unknown'
    if ($OS -and $OS.LastBootUpTime) {
        $uptimeSpan = (Get-Date) - $OS.LastBootUpTime
        $uptimeStr = [string]$uptimeSpan.Days + 'd ' + [string]$uptimeSpan.Hours + 'h ' + [string]$uptimeSpan.Minutes + 'm'
    }
    
    $netInfo = 'Offline'
    try {
        $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($route) {
            $ipAddr = Get-NetIPAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1
            $netAdapter = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex -ErrorAction SilentlyContinue
            if ($ipAddr) { $netInfo = $ipAddr.IPAddress + ' (' + $netAdapter.Name + ')' }
        }
    } catch {}
    
    $resVal = if ($Disp -and $Disp.CurrentHorizontalResolution -and $Disp.CurrentVerticalResolution) { '' + $Disp.CurrentHorizontalResolution + 'x' + $Disp.CurrentVerticalResolution + ' @ ' + $Disp.CurrentRefreshRate + 'Hz' } else { 'Unknown' }
    
    # Universal HDR Status Detection
    $hdrStatus = 'Not Supported'
    $monitors = @()
    try {
        $monitors = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers\MonitorDataStore' -ErrorAction SilentlyContinue | ForEach-Object {
            try { Get-ItemProperty $_.PSPath -ErrorAction Stop } catch {}
        }
    } catch {}
    if ($monitors) {
        $hasHdr = $monitors | Where-Object { $_.HDREnabled -eq 1 -or $_.AdvancedColorEnabled -eq 1 }
        $supportedHdr = $monitors | Where-Object { $_.HDREnabled -eq 0 -or $_.AdvancedColorEnabled -eq 0 -or $_.AutoColorManagementSupported -eq 1 -or $_.AdvancedColorSupported -eq 1 }
        if ($hasHdr) { $hdrStatus = 'Enabled' }
        elseif ($supportedHdr) { $hdrStatus = 'Disabled' }
    }

    # Universal ReBAR (Resizable BAR) Status Detection
    $rebarStatus = 'Not Supported'
    $isNvidia = $false
    $gpuDesc = if ($GPU -and $GPU.DriverDesc) { $GPU.DriverDesc } else { '' }
    $provider = if ($GPU -and $GPU.ProviderName) { $GPU.ProviderName } else { '' }
    if ($gpuDesc -like '*NVIDIA*' -or $provider -like '*NVIDIA*') { $isNvidia = $true }

    # 1. Primary NVIDIA Check via nvidia-smi BAR1 query
    if ($isNvidia -and (Get-Command 'nvidia-smi' -ErrorAction SilentlyContinue)) {
        $smiOut = & nvidia-smi -q 2>$null
        if ($smiOut) {
            $barLine = $smiOut | Select-String -Pattern 'BAR1 Memory Usage' -Context 0, 2
            if ($barLine -and $barLine.Context.PostContext.Count -gt 0) {
                $m = [regex]::Match($barLine.Context.PostContext[0], 'Total\s*:\s*(\d+)\s*MiB')
                if ($m.Success) {
                    $barMb = [int]$m.Groups[1].Value
                    if ($barMb -ge 1024) { $rebarStatus = 'Enabled' }
                    else {
                        if ($gpuDesc -match 'RTX\s*(30|40|50)|A\d{4}|L\d{2}') { $rebarStatus = 'Disabled' }
                        else { $rebarStatus = 'Not Supported' }
                    }
                }
            }
        }
    }

    # 2. Driver and Hardware Registry Flags (AMD SAM / Intel Arc / Generic ReBAR)
    if ($rebarStatus -eq 'Not Supported' -and $GPU) {
        foreach ($k in @('KMD_EnableResizableBAR', 'KMD_RebarControlMode', 'KMD_RebarControlSupport', 'SAMEnabled', 'EnableResizableBar', 'PcieResizableBar', 'RebarState')) {
            if ($GPU.$k -and [int]$GPU.$k -eq 1) {
                $rebarStatus = 'Enabled'
                break
            }
        }
    }

    # 3. PCIe Above-4G Decoding and 64-bit BAR Mapping via CIM
    if ($rebarStatus -eq 'Not Supported') {
        try {
            $pnp = Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue | Where-Object { $_.PNPClass -eq 'Display' }
            if ($pnp) {
                $memRanges = Get-CimAssociatedInstance -InputObject $pnp -ResultClassName Win32_DeviceMemoryAddress -ErrorAction SilentlyContinue
                $hasAbove4G = ($memRanges | Where-Object { [int64]$_.StartingAddress -gt 0xFFFFFFFF }) -ne $null
                if ($hasAbove4G) {
                    if ($gpuDesc -match 'RTX\s*(30|40|50)|RX\s*(6\d{3}|7\d{3}|8\d{3})|Arc\s*(A|B)\d{3}') {
                        $rebarStatus = 'Enabled'
                    }
                }
            }
        } catch {}
    }

    $osCap = if ($OS -and $OS.Caption) { $OS.Caption } else { 'Windows' }
    $osBld = if ($OS -and $OS.BuildNumber) { $OS.BuildNumber } else { 'Unknown' }
    $cpuName = if ($CPU -and $CPU.Name) { $CPU.Name.Trim() } else { 'Unknown' }
    $cpuCores = if ($CPU -and $CPU.NumberOfCores) { $CPU.NumberOfCores } else { 'Unknown' }
    $cpuThreads = if ($CPU -and $CPU.NumberOfLogicalProcessors) { $CPU.NumberOfLogicalProcessors } else { 'Unknown' }
    $moboVend = if ($Board -and $Board.Manufacturer) { $Board.Manufacturer } else { 'Unknown' }
    $moboProd = if ($Board -and $Board.Product) { $Board.Product } else { 'Unknown' }
    $biosV = if ($BIOS -and $BIOS.SMBIOSBIOSVersion) { $BIOS.SMBIOSBIOSVersion } else { 'Unknown' }
    
    Write-Output ('OSCaption=' + $osCap)
    Write-Output ('OSVersion=' + $OSVersion)
    Write-Output ('OSBuild=' + $osBld)
    Write-Output ('CPUName=' + $cpuName)
    Write-Output ('CPUCores=' + $cpuCores)
    Write-Output ('CPUThreads=' + $cpuThreads)
    Write-Output ('GPUName=' + $gpuName)
    Write-Output ('GPUVRAM=' + $gpuVRAM + ' GB')
    Write-Output ('GPUDriver=' + $gpuDriver)
    Write-Output ('RAMAmount=' + $ramAmount + ' GB')
    Write-Output ('RAMType=' + $ramType)
    Write-Output ('RAMRated=' + $ramRated)
    Write-Output ('RAMRunning=' + $ramRunning)
    Write-Output ('RAMManufacturer=' + $ramManufacturer)
    Write-Output ('RAMPartNumber=' + $ramPart)
    Write-Output ('MoboVendor=' + $moboVend)
    Write-Output ('MoboProduct=' + $moboProd)
    Write-Output ('BIOSVer=' + $biosV)
    Write-Output ('DiskSpace=' + $diskInfo)
    Write-Output ('Uptime=' + $uptimeStr)
    Write-Output ('NetworkIP=' + $netInfo)
    Write-Output ('Resolution=' + $resVal)
    # Universal Mouse Pointer Acceleration ("Enhance pointer precision") Detection
    $mouseAccel = 'Unknown'
    $mouseRegPaths = @()
    try {
        $ntAccMouse = New-Object System.Security.Principal.NTAccount($trueUser)
        $sidMouse = $ntAccMouse.Translate([System.Security.Principal.SecurityIdentifier]).Value
        if ($sidMouse -and (Test-Path "Registry::HKEY_USERS\$sidMouse\Control Panel\Mouse")) {
            $mouseRegPaths += "Registry::HKEY_USERS\$sidMouse\Control Panel\Mouse"
        }
    } catch {}
    $mouseRegPaths += 'HKCU:\Control Panel\Mouse'
    foreach ($mp in $mouseRegPaths) {
        $mProp = Get-ItemProperty -Path $mp -Name MouseSpeed, MouseThreshold1, MouseThreshold2 -ErrorAction SilentlyContinue
        if ($null -ne $mProp -and $null -ne $mProp.MouseSpeed) {
            if ([string]$mProp.MouseSpeed -eq '0') {
                $mouseAccel = 'Disabled'
            } else {
                $mouseAccel = 'Enabled'
            }
            break
        }
    }

    # Pending Reboot Detection (Component Based Servicing and Windows Update)
    $rebootPending = 'No'
    try {
        if ((Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') -or
            (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')) {
            $rebootPending = 'Yes'
        }
    } catch {}

    Write-Output ('ReBARStatus=' + $rebarStatus)
    Write-Output ('HDRStatus=' + $hdrStatus)
    Write-Output ('MouseAccelStatus=' + $mouseAccel)
    # Winget Downloader Detection
    $wingetDownloader = 'default'
    try {
        $wgLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
        $wgSettingsPath = "$wgLocalAppData\Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json"
        if (Test-Path $wgSettingsPath) {
            $wgLines = (Get-Content -Path $wgSettingsPath -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*//' }) -join "`n"
            $wgJson = ConvertFrom-Json $wgLines
            if ($wgJson.network.downloader -eq 'wininet') {
                $wingetDownloader = 'wininet'
            }
        }
    } catch {}

    Write-Output ('RebootPending=' + $rebootPending)
    Write-Output ('WingetDownloader=' + $wingetDownloader)
    Write-Output ('TrueUser=' + $trueUser)
    $ErrorActionPreference = $prevEap
}
elseif ($action -eq 'search') {
    try {
        if (-not $query) { return }
        
        # Sanitize input to allow only alphanumeric, space, and safe characters: ._-:+*?
        $query = ($query -replace '[^a-zA-Z0-9\s._\-:+*?]', '').Trim()
        if ($query -eq '') { return }
        
        $hasWildcards = $query.Contains('*') -or $query.Contains('?')
        # Generate clean query for Winget search (by extracting the longest contiguous alphanumeric part)
        if ($hasWildcards) {
            $parts = $query -split '\*|\?' | Where-Object { $_.Trim() -ne '' }
            if ($parts) {
                $wingetQuery = ($parts | Sort-Object Length -Descending | Select-Object -First 1).Trim()
            } else {
                $wingetQuery = $query
            }
        } else {
            $wingetQuery = $query
        }
        
        $matchPattern = "*$query*"
        
        # 1. Query Winget search
        $wingetOut = @(& $wingetPath search --query $wingetQuery --accept-source-agreements) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
        
        $processedIds = [System.Collections.Generic.HashSet[string]]::new()
        $processedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $filteredItems = @()
        
        $foundHeader = $false
        $idxId = -1
        $idxVersion = -1
        $idxSource = -1
        $idxMatch = -1
        
        foreach ($line in $wingetOut) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith('-') -or $t.StartsWith([char]0x2500)) {
                continue
            }
            if ($t -match '^Name\s+Id|^Navn\s+ID|^ID\s+Vers|^Id\s+Version') {
                $foundHeader = $true
                $headerLine = $line
                
                $matchId = [regex]::Match($headerLine, '\b(Id|ID)\b')
                if ($matchId.Success) { $idxId = $matchId.Index }
                
                $matchVer = [regex]::Match($headerLine, '\b(Version|Versjon|Vers|Ver)\b')
                if ($matchVer.Success) { $idxVersion = $matchVer.Index }
                
                $matchSrc = [regex]::Match($headerLine, '\b(Source|Kilde|Kjelde)\b')
                if ($matchSrc.Success) { $idxSource = $matchSrc.Index }
                
                $matchMatch = [regex]::Match($headerLine, '\b(Match|Samsvar)\b')
                if ($matchMatch.Success) { $idxMatch = $matchMatch.Index }
                
                continue
            }
            if ($foundHeader) {
                $lineLen = $line.Length
                if ($lineLen -eq 0) { continue }
                
                $name = ""
                $id = ""
                $version = ""
                $source = ""
                
                if ($idxId -gt 0 -and $idxVersion -gt 0 -and $idxSource -gt 0) {
                    $name = $line.Substring(0, [math]::Min($idxId, $lineLen)).Trim()
                    $id = $line.Substring($idxId, [math]::Min(($idxVersion - $idxId), ($lineLen - $idxId))).Trim()
                    
                    if ($lineLen -gt $idxVersion) {
                        if ($idxMatch -gt $idxVersion -and $lineLen -gt $idxMatch) {
                            $version = $line.Substring($idxVersion, ($idxMatch - $idxVersion)).Trim()
                        } else {
                            $version = $line.Substring($idxVersion, [math]::Min(($idxSource - $idxVersion), ($lineLen - $idxVersion))).Trim()
                        }
                    }
                    $source = if ($lineLen -gt $idxSource) { $line.Substring($idxSource).Trim() } else { "" }
                } else {
                    # Fallback split
                    $parts = $t -split '\s+'
                    if ($parts.Count -ge 4) {
                        $source = $parts[-1]
                        $version = $parts[-2]
                        $id = $parts[-3]
                        $name = $parts[0..($parts.Count-4)] -join ' '
                    } else {
                        continue
                    }
                }
                
                $publisher = "Unknown"
                if ($id -match '^([^.]+)\.') {
                    $publisher = $Matches[1]
                } else {
                    $publisher = $source
                }
                
                # Post-filter by publisher if requested
                if ($byPublisher -eq 'true') {
                    if ($publisher -notlike $matchPattern) {
                        continue
                    }
                }
                
                if ($name -and $id) {
                    # Post-filter by wildcard query (case-insensitive substring match)
                    if ($name -notlike $matchPattern -and $id -notlike $matchPattern -and $publisher -notlike $matchPattern) {
                        continue
                    }
                    
                    if (-not $processedIds.Contains($id)) {
                        $processedIds.Add($id) | Out-Null
                        $processedNames.Add($name) | Out-Null
                        $filteredItems += [PSCustomObject]@{
                            Name = $name
                            Id = $id
                            Version = $version
                            Source = $source
                            Publisher = $publisher
                            Date = "Unknown"
                        }
                    }
                }
            }
        }
        
        # 2. Query Store CLI search if available
        if (Get-Command store -ErrorAction SilentlyContinue) {
            $storeQuery = if ($hasWildcards) {
                $parts = $query -split '\*|\?' | Where-Object { $_.Trim() -ne '' }
                if ($parts) {
                    ($parts | Sort-Object Length -Descending | Select-Object -First 1).Trim()
                } else {
                    $query
                }
            } else {
                $query
            }
            $storeOut = @($null | store search $storeQuery) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.Trim() }
            $currentItem = $null
            $storeItems = @()
            
            foreach ($line in $storeOut) {
                $cBoxV = [char]0x2502
                $cBoxTop = [char]0x250C
                $cBoxMid = [char]0x251C
                $cBoxBot = [char]0x2514
                if ($line -like ('*' + $cBoxV + '*' + $cBoxV + '*' + $cBoxV + '*' + $cBoxV + '*')) {
                    if ($line.Contains([string]$cBoxTop) -or $line.Contains([string]$cBoxMid) -or $line.Contains([string]$cBoxBot) -or ($line -match 'Name\\s+.\\s+Publisher')) {
                        continue
                    }
                    $parts = $line.Split($cBoxV)
                    if ($parts.Count -ge 6) {
                        $sName = $parts[1].Trim()
                        $sId = $parts[2].Trim()
                        $sPublisher = $parts[3].Trim()
                        
                        if ($sId -ne '') {
                            if ($currentItem -ne $null) {
                                $storeItems += $currentItem
                            }
                            $currentItem = [PSCustomObject]@{
                                Name = $sName
                                Id = "store:" + $sId
                                Version = "Store"
                                Source = "msstore"
                                Publisher = $sPublisher
                            }
                        } else {
                            if ($currentItem -ne $null) {
                                if ($sName -ne '') {
                                    $currentItem.Name = ($currentItem.Name + " " + $sName).Trim()
                                }
                                if ($sPublisher -ne '') {
                                    $currentItem.Publisher = ($currentItem.Publisher + " " + $sPublisher).Trim()
                                }
                            }
                        }
                    }
                }
            }
            if ($currentItem -ne $null) {
                $storeItems += $currentItem
            }
            
            foreach ($item in $storeItems) {
                # Post-filter by publisher if requested
                if ($byPublisher -eq 'true') {
                    if ($item.Publisher -notlike $matchPattern) {
                        continue
                    }
                }
                # Post-filter by wildcard query (case-insensitive substring match)
                if ($item.Name -notlike $matchPattern -and $item.Id -notlike $matchPattern -and $item.Publisher -notlike $matchPattern) {
                    continue
                }
                if (-not $processedNames.Contains($item.Name) -and -not $processedIds.Contains($item.Id)) {
                    $processedNames.Add($item.Name) | Out-Null
                    $processedIds.Add($item.Id) | Out-Null
                    $filteredItems += [PSCustomObject]@{
                        Name = $item.Name
                        Id = $item.Id
                        Version = $item.Version
                        Source = $item.Source
                        Publisher = $item.Publisher
                        Date = "Unknown"
                    }
                }
            }
        }
        
        # 3. Fetch Release Dates in parallel for Winget packages
        $wingetItems = @($filteredItems | Where-Object { $_.Source -eq 'winget' })
        if ($wingetItems.Count -gt 0) {
            $pool = [runspacefactory]::CreateRunspacePool(1, 30)
            $pool.Open()
            $jobs = [System.Collections.Generic.List[PSCustomObject]]::new()
            
            foreach ($item in $wingetItems) {
                $ps = [PowerShell]::Create().AddScript({
                    param($pkgId, $wingetCmd)
                    $out = & $wingetCmd show --id $pkgId --accept-source-agreements 2>$null
                    $date = "Unknown"
                    foreach ($line in $out) {
                        if ($line -match 'Release Date:\s*(.*)') {
                            $date = $Matches[1].Trim()
                            break
                        }
                    }
                    return $date
                }).AddArgument($item.Id).AddArgument($wingetPath)
                $ps.RunspacePool = $pool
                $jobs.Add([PSCustomObject]@{
                    Item = $item
                    PowerShell = $ps
                    Handle = $ps.BeginInvoke()
                })
            }
            
            foreach ($job in $jobs) {
                $date = $job.PowerShell.EndInvoke($job.Handle)
                $job.PowerShell.Dispose()
                $job.Item.Date = $date
            }
            $pool.Close()
        }
        
        foreach ($item in $filteredItems) {
            Write-Output ($item.Name + '|' + $item.Id + '|' + $item.Version + '|' + $item.Source + '|' + $item.Publisher + '|' + $item.Date)
        }
    } catch {
        Write-Output "ERROR: $_"
    }
}
elseif ($action -eq 'heal-appdata-acl') {
    $verbose = ($query -eq 'verbose')
    Write-Host " [AppData Sandbox and ACL Integrity Guard]" -ForegroundColor Cyan
    
    $targetLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
    if (-not $targetLocalAppData -or -not (Test-Path $targetLocalAppData)) {
        Write-Host "  Error: LocalAppData path not found for user $trueUser." -ForegroundColor Red
        return
    }
    
    $sandboxSid = "*S-1-15-2-1"
    $adminSid = "S-1-5-32-544"
    $systemSid = "S-1-5-18"
    
    # 1. Grant mandatory Chromium/Electron sandbox read/execute ACE to root folders
    $rootTargets = @($targetLocalAppData)
    $googlePath = Join-Path $targetLocalAppData "Google"
    if (Test-Path $googlePath) { $rootTargets += $googlePath }
    $programsPath = Join-Path $targetLocalAppData "Programs"
    if (Test-Path $programsPath) { $rootTargets += $programsPath }
    
    foreach ($rt in $rootTargets) {
        if ($verbose) { Write-Host "  Verifying sandbox ACE on root folder: $rt" -ForegroundColor Gray }
        $null = icacls $rt /grant "$($sandboxSid):(OI)(CI)(RX)" /C /Q
    }
    
    # 2. Scan top-level directories in LocalAppData and LocalAppData\Programs
    $scanFolders = @($targetLocalAppData)
    if (Test-Path $programsPath) { $scanFolders += $programsPath }
    
    $excludedPattern = '^(Antigravity|Packages|Microsoft|ElevatedDiagnostics)$'
    $repairedCount = 0
    $scannedCount = 0
    
    foreach ($baseFolder in $scanFolders) {
        $subDirs = Get-ChildItem -Path $baseFolder -Directory -ErrorAction SilentlyContinue
        if (-not $subDirs) { continue }
        
        foreach ($dir in $subDirs) {
            $dirName = $dir.Name
            if ($dirName -match $excludedPattern) {
                if ($verbose) { Write-Host "  Skipping protected directory: $dirName" -ForegroundColor Gray }
                continue
            }
            $scannedCount++
            $dirPath = $dir.FullName
            
            $acl = Get-Acl -Path $dirPath -ErrorAction SilentlyContinue
            if (-not $acl) { continue }
            
            $ownerSid = $null
            try {
                $ownerAcc = New-Object System.Security.Principal.NTAccount($acl.Owner)
                $ownerSid = $ownerAcc.Translate([System.Security.Principal.SecurityIdentifier]).Value
            } catch {
                $ownerSid = $acl.Owner
            }
            
            $needsRepair = $false
            if ($ownerSid -eq $adminSid -or $ownerSid -eq $systemSid -or
                $ownerSid -like "*$adminSid*" -or $ownerSid -like "*$systemSid*" -or
                $acl.Owner -match 'Administrat' -or $acl.Owner -match 'SYSTEM') {
                $needsRepair = $true
            }
            
            if ($needsRepair) {
                Write-Host "  [REPAIRING] Found elevated ownership on: $dirPath (Owner: $($acl.Owner))" -ForegroundColor Yellow
                $null = takeown /F $dirPath /R /D Y 2>$null
                $null = icacls $dirPath /setowner $trueUser /T /C /Q
                $null = icacls $dirPath /reset /T /C /Q
                $null = icacls $dirPath /grant "$($sandboxSid):(OI)(CI)(RX)" /T /C /Q
                Write-Host "  [REPAIRED] $dirName : Restored ownership to $trueUser and granted sandbox ACLs" -ForegroundColor Green
                $repairedCount++
            } else {
                if ($verbose) {
                    Write-Host "  [OK] $dirName : Owner is valid ($($acl.Owner))" -ForegroundColor Gray
                }
            }
        }
    }
    
    Write-Host "  Scan completed. Scanned: $scannedCount directories, Repaired: $repairedCount directories." -ForegroundColor Cyan
}
elseif ($action -eq 'outdated') {
    try {
        Write-Host " [1/2] Updating Winget sources..." -ForegroundColor Yellow
        & $wingetPath source update --name winget --accept-source-agreements 2>$null | Out-Null
        
        # 1. Query user-scoped packages from winget list --scope user
        $userScopeIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $userScopeNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        
        $userListOut = @(& $wingetPath list --scope user --accept-source-agreements 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
        $foundHeader = $false
        $idxId = -1
        $idxVersion = -1
        foreach ($line in $userListOut) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith('-') -or $t.StartsWith([char]0x2500)) { continue }
            if ($t -match '^Name\s+Id|^Navn\s+ID|^ID\s+Vers|^Id\s+Version') {
                $foundHeader = $true
                $headerLine = $line
                $matchId = [regex]::Match($headerLine, '\b(Id|ID)\b')
                if ($matchId.Success) { $idxId = $matchId.Index }
                $matchVer = [regex]::Match($headerLine, '\b(Version|Versjon|Vers|Ver)\b')
                if ($matchVer.Success) { $idxVersion = $matchVer.Index }
                continue
            }
            if ($foundHeader -and $idxId -gt 0 -and $idxVersion -gt 0) {
                $lineLen = $line.Length
                if ($lineLen -gt $idxId) {
                    $uName = $line.Substring(0, [math]::Min($idxId, $lineLen)).Trim()
                    $uId = $line.Substring($idxId, [math]::Min(($idxVersion - $idxId), ($lineLen - $idxId))).Trim()
                    if ($uId) { $userScopeIds.Add($uId) | Out-Null }
                    if ($uName) { $userScopeNames.Add($uName) | Out-Null }
                }
            }
        }

        # 2. Query Windows Registry for per-user uninstall keys (HKCU and interactive user's hive)
        $regUninstallPaths = @(
            "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*",
            "HKCU:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
        )
        try {
            $ntAcc = New-Object System.Security.Principal.NTAccount($trueUser)
            $sidVal = $ntAcc.Translate([System.Security.Principal.SecurityIdentifier]).Value
            if ($sidVal) {
                if (Test-Path "Registry::HKEY_USERS\$sidVal\Software\Microsoft\Windows\CurrentVersion\Uninstall") {
                    $regUninstallPaths += "Registry::HKEY_USERS\$sidVal\Software\Microsoft\Windows\CurrentVersion\Uninstall\*"
                }
                if (Test-Path "Registry::HKEY_USERS\$sidVal\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall") {
                    $regUninstallPaths += "Registry::HKEY_USERS\$sidVal\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*"
                }
            }
        } catch {}

        $targetLocalApp = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
        $targetRoamApp = if (Test-Path "C:\Users\$trueUser\AppData\Roaming") { "C:\Users\$trueUser\AppData\Roaming" } else { $env:APPDATA }
        $userProfileDirs = @(
            $targetLocalApp,
            $targetRoamApp,
            $env:USERPROFILE,
            "C:\Users\$trueUser"
        ) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique

        foreach ($rup in $regUninstallPaths) {
            $regItems = Get-ItemProperty $rup -ErrorAction SilentlyContinue
            if ($regItems) {
                foreach ($item in $regItems) {
                    $pChild = $item.PSChildName
                    $dName = $item.DisplayName
                    $iLoc = $item.InstallLocation
                    $uStr = $item.UninstallString
                    $dIcon = $item.DisplayIcon
                    
                    if ($pChild) { $userScopeIds.Add($pChild) | Out-Null }
                    if ($dName) { $userScopeNames.Add($dName) | Out-Null }
                    
                    foreach ($upd in $userProfileDirs) {
                        if (($iLoc -and $iLoc.StartsWith($upd, [System.StringComparison]::OrdinalIgnoreCase)) -or
                            ($uStr -and $uStr.IndexOf($upd, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) -or
                            ($dIcon -and $dIcon.IndexOf($upd, [System.StringComparison]::OrdinalIgnoreCase) -ge 0)) {
                            if ($pChild) { $userScopeIds.Add($pChild) | Out-Null }
                            if ($dName) { $userScopeNames.Add($dName) | Out-Null }
                            break
                        }
                    }
                }
            }
        }

        $incUnknown = ($env:includeUnknownVer -eq '1')
        $exclSelf = ($env:excludeSelfUpdating -ne '0')
        $autoExcludedIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($exId in @(
            'Blizzard.BattleNet',
            'EpicGames.EpicOnlineServices',
            'EpicGames.EpicGamesLauncher',
            'CreativeTechnology.OpenAL',
            'Valve.Steam',
            'Discord.Discord',
            'Discord.PTB',
            'Discord.Canary',
            'Microsoft.WSL',
            '9P9TQF7MRM4R',
            'Ubisoft.Connect',
            'ElectronicArts.EADesktop',
            'RockstarGames.Launcher',
            'GOG.Galaxy'
        )) {
            $autoExcludedIds.Add($exId) | Out-Null
        }

        $pinnedIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        try {
            $pinCheckOut = @(& $wingetPath pin list 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '' -replace '.\x08', '' -replace '\x08', '') -split '[\r\n]+' } | ForEach-Object { $_.TrimEnd() }
            $fPinHdr = $false
            $seenPinSep = $false
            $pIdxId = -1
            $pIdxVer = -1
            $pIdxSrc = -1
            foreach ($pLine in $pinCheckOut) {
                $pt = $pLine.Trim()
                if ($pt -eq '' -or $pt -match '^[\-\s\\/|]+$') {
                    if ($pt.StartsWith('---')) { $seenPinSep = $true }
                    continue
                }
                if ($pt.StartsWith([char]0x2500)) {
                    $seenPinSep = $true
                    continue
                }
                $hdrMatch = [regex]::Match($pLine, '(Name\s+Id|Navn\s+ID|ID\s+Vers|Id\s+Version).*')
                if ($hdrMatch.Success) {
                    $fPinHdr = $true
                    $hdrStr = $hdrMatch.Value
                    $mPinId = [regex]::Match($hdrStr, '\b(Id|ID)\b')
                    if ($mPinId.Success) { $pIdxId = $mPinId.Index }
                    $mPver = [regex]::Match($hdrStr, '\b(Version|Versjon|Vers|Ver)\b')
                    if ($mPver.Success) { $pIdxVer = $mPver.Index }
                    $mPsrc = [regex]::Match($hdrStr, '\b(Source|Kilde|Kjelde)\b')
                    if ($mPsrc.Success) { $pIdxSrc = $mPsrc.Index }
                    continue
                }
                if ($fPinHdr -and $pIdxId -gt 0 -and $pLine.Length -gt $pIdxId) {
                    $endIdx = if ($pIdxVer -gt $pIdxId -and $pLine.Length -ge $pIdxVer) { $pIdxVer } elseif ($pIdxSrc -gt $pIdxId -and $pLine.Length -ge $pIdxSrc) { $pIdxSrc } else { $pLine.Length }
                    $extractedPinId = $pLine.Substring($pIdxId, ($endIdx - $pIdxId)).Trim()
                    if ($extractedPinId) { $pinnedIds.Add($extractedPinId) | Out-Null }
                } elseif ($seenPinSep) {
                    $pParts = $pt -split '\s+'
                    if ($pParts.Count -ge 5) {
                        $extractedPinId = $pParts[-4].Trim()
                        if ($extractedPinId) { $pinnedIds.Add($extractedPinId) | Out-Null }
                    }
                }
            }
        } catch {}

        Write-Host " [2/2] Querying Winget package updates..." -ForegroundColor Yellow
        if ($incUnknown) {
            $out1 = @(& $wingetPath upgrade --include-unknown --accept-source-agreements --source winget 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
            $out2 = @(& $wingetPath upgrade --include-unknown --accept-source-agreements --source msstore 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
        } else {
            $out1 = @(& $wingetPath upgrade --accept-source-agreements --source winget 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
            $out2 = @(& $wingetPath upgrade --accept-source-agreements --source msstore 2>$null) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
        }
        
        $upgradeList = @()
        $streams = @($out1, $out2)
        foreach ($st in $streams) {
            if (-not $st) { continue }
            $foundHeader = $false
            $idxId = -1
            $idxVersion = -1
            $idxAvail = -1
            $idxSource = -1
            foreach ($line in $st) {
                $t = $line.Trim()
                if ($t -eq '' -or $t.StartsWith('-') -or $t.StartsWith([char]0x2500) -or $t -match 'lastet\s+ned|downloading') {
                    continue
                }
                if ($t -match '^Name\s+Id|^Navn\s+ID|^ID\s+Vers|^Id\s+Version') {
                    $foundHeader = $true
                    $headerLine = $line
                    $matchId = [regex]::Match($headerLine, '\b(Id|ID)\b')
                    if ($matchId.Success) { $idxId = $matchId.Index }
                    $matchVer = [regex]::Match($headerLine, '\b(Version|Versjon|Vers|Ver)\b')
                    if ($matchVer.Success) { $idxVersion = $matchVer.Index }
                    $matchAvail = [regex]::Match($headerLine, '\b(Available|Tilgjengelig)\b')
                    if ($matchAvail.Success) { $idxAvail = $matchAvail.Index }
                    $matchSrc = [regex]::Match($headerLine, '\b(Source|Kilde|Kjelde)\b')
                    if ($matchSrc.Success) { $idxSource = $matchSrc.Index }
                    continue
                }
                if ($foundHeader -and $idxId -gt 0 -and $idxVersion -gt 0 -and $idxAvail -gt 0) {
                    $lineLen = $line.Length
                    if ($lineLen -le $idxId) { continue }
                    $rowName = $line.Substring(0, [math]::Min($idxId, $lineLen)).Trim()
                    $rowId = $line.Substring($idxId, [math]::Min(($idxVersion - $idxId), ($lineLen - $idxId))).Trim()
                    $rowCur = if ($lineLen -gt $idxVersion) {
                        if ($lineLen -ge $idxAvail) {
                            $line.Substring($idxVersion, ($idxAvail - $idxVersion)).Trim()
                        } else {
                            $line.Substring($idxVersion).Trim()
                        }
                    } else { "" }
                    $rowNew = if ($lineLen -gt $idxAvail) {
                        if ($idxSource -gt $idxAvail -and $lineLen -ge $idxSource) {
                            $line.Substring($idxAvail, ($idxSource - $idxAvail)).Trim()
                        } else {
                            $line.Substring($idxAvail).Trim()
                        }
                    } else { "" }
                    if ($rowName -and $rowId -and $rowName -ne "Name" -and $rowName -ne "Navn" -and $rowId -ne "Id" -and $rowId -ne "ID") {
                        $upgradeList += [PSCustomObject]@{ Name = $rowName; Id = $rowId; CurVer = $rowCur; NewVer = $rowNew }
                    }
                } else {
                    $parts = $t -split '\s+'
                    if ($parts.Count -ge 4) {
                        $rowNew = $parts[-1]
                        $rowCur = $parts[-2]
                        $rowId = $parts[-3]
                        $rowName = $parts[0..($parts.Count-4)] -join ' '
                        if ($rowName -and $rowId -and $rowName -ne "Name" -and $rowName -ne "Navn" -and $rowId -ne "Id" -and $rowId -ne "ID") {
                            $upgradeList += [PSCustomObject]@{ Name = $rowName; Id = $rowId; CurVer = $rowCur; NewVer = $rowNew }
                        }
                    }
                }
            }
        }
        
        $processedIds = [System.Collections.Generic.HashSet[string]]::new()
        $processedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        
        foreach ($uItem in $upgradeList) {
            $name = $uItem.Name
            $id = $uItem.Id
            $curVer = $uItem.CurVer
            $newVer = $uItem.NewVer
            
            $valid = $false
            if (($newVer -match '^[a-zA-Z]*\d' -or $newVer -eq 'Unknown' -or $newVer -match '\.') -and
                ($curVer -match '^[a-zA-Z]*\d' -or $curVer -eq 'Unknown' -or $curVer -match '\.')) {
                if ($id -match '^[a-zA-Z0-9]{12}$' -or $id -match '^[a-zA-Z0-9._-]+$') {
                    $valid = $true
                }
            }
            if (-not $incUnknown -and $curVer -eq 'Unknown') {
                $valid = $false
            }
            if ($exclSelf -and ($autoExcludedIds.Contains($id) -or $id -like 'RiotGames.*' -or $id -like 'Discord.*')) {
                $valid = $false
            }
            if ($pinnedIds.Contains($id)) {
                $valid = $false
            }
            if ($valid -and $name -and $id) {
                if (-not $processedIds.Contains($id)) {
                    $processedIds.Add($id) | Out-Null
                    $processedNames.Add($name) | Out-Null
                    
                    # Accurate User vs Machine scope determination
                    $isUserScope = $false
                    if ($userScopeIds.Contains($id) -or $userScopeNames.Contains($name)) {
                        $isUserScope = $true
                    } else {
                        foreach ($uid in $userScopeIds) {
                            if ($uid -and ($id -like "*$uid*" -or $uid -like "*$id*")) {
                                $isUserScope = $true
                                break
                            }
                        }
                        if (-not $isUserScope) {
                            foreach ($unm in $userScopeNames) {
                                if ($unm -and ($name -like "*$unm*" -or $unm -like "*$name*")) {
                                    $isUserScope = $true
                                    break
                                }
                            }
                        }
                        if (-not $isUserScope -and $userProfileDirs) {
                            foreach ($upd in $userProfileDirs) {
                                if ((Test-Path "$upd\$name") -or (Test-Path "$upd\Programs\$name") -or
                                    (Test-Path "$upd\$id") -or (Test-Path "$upd\Programs\$id")) {
                                    $isUserScope = $true
                                    break
                                }
                            }
                        }
                    }
                    $scope = if ($isUserScope) { "user" } else { "machine" }
                    
                    # Smart Scope Upgrades filtering
                    if ($isAdmin -and $env:includeUserScopeAdmin -ne '1') {
                        # Elevated default: ONLY return machine-scoped packages
                        if ($scope -eq "machine") {
                            Write-Output ($name + '|' + $id + '|' + $curVer + '|' + $newVer + '|' + $scope)
                        }
                    } else {
                        # Non-elevated or Admin with user-scope display enabled: return both
                        Write-Output ($name + '|' + $id + '|' + $curVer + '|' + $newVer + '|' + $scope)
                    }
                }
            }
        }
    } catch {
        Write-Output "ERROR: $_"
    }
}
elseif ($action -eq 'store-updates') {
    try {
        if (Get-Command store -ErrorAction SilentlyContinue) {
            $storeOut = @($null | store updates) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.Trim() }
            $seenStoreNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($line in $storeOut) {
                $cBoxV = [char]0x2502
                $cBoxTop = [char]0x250C
                $cBoxMid = [char]0x251C
                $cBoxBot = [char]0x2514
                if ($line -like ('*' + $cBoxV + '*' + $cBoxV + '*' + $cBoxV + '*' + $cBoxV + '*')) {
                    if ($line.Contains([string]$cBoxTop) -or $line.Contains([string]$cBoxMid) -or $line.Contains([string]$cBoxBot) -or ($line -match 'Name\\s+.\\s+Publisher')) {
                        continue
                    }
                    $parts = $line.Split($cBoxV)
                    if ($parts.Count -ge 5) {
                        $sName = $parts[1].Trim()
                        $sPub  = $parts[2].Trim()
                        $sVer  = $parts[3].Trim()
                        $sDate = $parts[4].Trim()
                        if ($sName -and (-not $seenStoreNames.Contains($sName))) {
                            $seenStoreNames.Add($sName) | Out-Null
                            Write-Output ($sName + '|' + $sPub + '|' + $sVer + '|' + $sDate)
                        }
                    }
                }
            }
        }
    } catch {
        Write-Output "ERROR: $_"
    }
}
elseif ($action -eq 'installed-list') {
    try {
        $query = $env:filterQuery
        if ($query) {
            $query = ($query -replace '[^a-zA-Z0-9\s._\-:+*?]', '').Trim()
        }
        $matchPattern = if ($query -and $query -ne '') { "*$query*" } else { $null }
        
        $wingetOut = @(& $wingetPath list --accept-source-agreements) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '') -split '\r?\n' } | ForEach-Object { $_.TrimEnd() }
        
        $processedIds = [System.Collections.Generic.HashSet[string]]::new()
        $processedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        $filteredItems = @()
        
        $foundHeader = $false
        $idxId = -1
        $idxVersion = -1
        $idxSource = -1
        $idxAvail = -1
        
        foreach ($line in $wingetOut) {
            $t = $line.Trim()
            if ($t -eq '' -or $t.StartsWith('-') -or $t.StartsWith([char]0x2500)) {
                continue
            }
            if ($t -match '^Name\s+Id|^Navn\s+ID|^ID\s+Vers|^Id\s+Version') {
                $foundHeader = $true
                $headerLine = $line
                
                $matchId = [regex]::Match($headerLine, '\b(Id|ID)\b')
                if ($matchId.Success) { $idxId = $matchId.Index }
                
                $matchVer = [regex]::Match($headerLine, '\b(Version|Versjon|Vers|Ver)\b')
                if ($matchVer.Success) { $idxVersion = $matchVer.Index }
                
                $matchAvail = [regex]::Match($headerLine, '\b(Available|Tilgjengelig)\b')
                if ($matchAvail.Success) { $idxAvail = $matchAvail.Index }
                
                $matchSrc = [regex]::Match($headerLine, '\b(Source|Kilde|Kjelde)\b')
                if ($matchSrc.Success) { $idxSource = $matchSrc.Index }
                
                continue
            }
            if ($foundHeader) {
                $lineLen = $line.Length
                if ($lineLen -eq 0) { continue }
                
                $name = ""
                $id = ""
                $version = ""
                $source = ""
                
                if ($idxId -gt 0 -and $idxVersion -gt 0) {
                    $name = $line.Substring(0, [math]::Min($idxId, $lineLen)).Trim()
                    
                    if ($idxSource -gt 0 -and $lineLen -gt $idxSource) {
                        $id = $line.Substring($idxId, ($idxVersion - $idxId)).Trim()
                        if ($idxAvail -gt $idxVersion -and $idxSource -gt $idxAvail) {
                            $version = $line.Substring($idxVersion, ($idxAvail - $idxVersion)).Trim()
                        } else {
                            $version = $line.Substring($idxVersion, ($idxSource - $idxVersion)).Trim()
                        }
                        $source = $line.Substring($idxSource).Trim()
                    } else {
                        $id = $line.Substring($idxId, [math]::Min(($idxVersion - $idxId), ($lineLen - $idxId))).Trim()
                        if ($idxAvail -gt $idxVersion -and $lineLen -gt $idxAvail) {
                            $version = $line.Substring($idxVersion, ($idxAvail - $idxVersion)).Trim()
                        } else {
                            $version = if ($lineLen -gt $idxVersion) { $line.Substring($idxVersion).Trim() } else { "" }
                        }
                        $source = ""
                    }
                } else {
                    # Fallback split
                    $parts = $t -split '\s+'
                    if ($parts.Count -ge 3) {
                        $version = $parts[-1]
                        $id = $parts[-2]
                        $name = $parts[0..($parts.Count-3)] -join ' '
                        $source = ""
                    } else {
                        continue
                    }
                }
                
                # Skip entries that represent headers/dashes just in case
                if ($name -eq "Name" -or $id -eq "Id" -or $name.StartsWith("---")) {
                    continue
                }
                
                $publisher = "Unknown"
                if ($id -match '^([^.]+)\.') {
                    $publisher = $Matches[1]
                } else {
                    $publisher = if ($source) { $source } else { "Unknown" }
                }
                
                $effectiveSrc = if ($source) { $source } else { "Local" }
                $displayId = $id
                if ($id -like 'ARP\*' -or $id -match '^\{[0-9A-Fa-f\-]+\}') {
                    $displayId = "(Local / Registry)"
                } elseif ($id -like 'MSIX\*') {
                    $displayId = "(Local / MSIX)"
                } elseif ($effectiveSrc -eq 'Local' -and $id -notmatch '\.') {
                    $displayId = "(Local App)"
                }

                if ($name -and $id) {
                    # Post-filter by wildcard query (case-insensitive substring match) if matchPattern is defined
                    if ($matchPattern) {
                        if ($name -notlike $matchPattern -and $id -notlike $matchPattern -and $publisher -notlike $matchPattern) {
                            continue
                        }
                    }
                    
                    if (-not $processedIds.Contains($id)) {
                        $processedIds.Add($id) | Out-Null
                        $filteredItems += [PSCustomObject]@{
                            Name = $name
                            Id = $id
                            Version = $version
                            Source = $effectiveSrc
                            Publisher = $displayId
                        }
                    }
                }
            }
        }
        
        # Filter out noisy internal Windows runtimes and duplicate MSIX wrappers unless showSystemRuntimes == '1'
        if ($env:showSystemRuntimes -ne '1') {
            $managedNames = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($fi in $filteredItems) {
                if ($fi.Source -eq 'winget' -or $fi.Source -eq 'msstore') {
                    $managedNames.Add($fi.Name) | Out-Null
                }
            }
            $runtimeRegex = '^(Microsoft \.Net Native|Microsoft\.UI\.Xaml|WinAppRuntime\.|Windows App Runtime DDLM|WindowsAppRuntime\.|Microsoft Engagement Framework|Widgets Platform Runtime|Windows Web Experience Pack|Windows Package Manager Source|Microsoft\.Office\.ActionsServer|OfficePushNotificationsUtility|Kinect for Windows Speech Recognition|Microsoft Server Speech|Microsoft Visual C\+\+ .* UWP )|(bildeutvidelse|videoutvidelser?|medieutvidelser?|Video Extension|Image Extension|grensesnittpakke|\.SparseApp|Context Menu)$'
            $filteredItems = @($filteredItems | Where-Object {
                $keep = $true
                if ($_.Name -match $runtimeRegex -or $_.Id -match '^(MSIX\\Microsoft\.(UI\.Xaml|NET\.Native|VCLibs|WindowsAppRuntime|Services\.Store\.Engagement))') {
                    $keep = $false
                } elseif ($_.Source -eq 'Local' -and $managedNames.Contains($_.Name)) {
                    $keep = $false
                }
                $keep
            })
        }

        # Sort installed items alphabetically by name
        $filteredItems = $filteredItems | Sort-Object Name
        
        # Output pipe-delimited format: Name|Id|Version|Source|DisplayId|Date
        foreach ($item in $filteredItems) {
            Write-Output ($item.Name + '|' + $item.Id + '|' + $item.Version + '|' + $item.Source + '|' + $item.Publisher + '|Unknown')
        }
    } catch {
        Write-Output "ERROR: $_"
    }
}
elseif ($action -eq 'installed-grid') {
    Get-ItemProperty HKLM:\Software\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName } |
        Select-Object DisplayName, DisplayVersion, Publisher,
            @{Name='InstallDate'; Expression={
                $d = $_.InstallDate
                if ($d -match '^\d{8}$') { $d.Insert(6, '-').Insert(4, '-') } else { $d }
            }},
            @{Name='Size (MB)'; Expression={
                if ($_.EstimatedSize) { [math]::Round($_.EstimatedSize / 1024, 1) } else { $null }
            }},
            InstallLocation, UninstallString, QuietUninstallString, URLInfoAbout |
        Sort-Object DisplayName |
        Out-GridView -Title "Installed Software" -Wait
}
elseif ($action -eq 'wusearch') {
    try {
        $Session = New-Object -ComObject Microsoft.Update.Session
        $Searcher = $Session.CreateUpdateSearcher()
        $SearchResult = $Searcher.Search("IsInstalled=0 and IsHidden=0")
        $Updates = $SearchResult.Updates
        if ($Updates.Count -eq 0) {
            Write-Output "NO_UPDATES"
        } else {
            for ($i=0; $i -lt $Updates.Count; $i++) {
                $update = $Updates.Item($i)
                Write-Output (" - " + $update.Title)
            }
        }
    } catch {
        Write-Output "ERROR: $_"
    }
}
elseif ($action -eq 'wuinstall') {
    try {
        $Session = New-Object -ComObject Microsoft.Update.Session
        $Searcher = $Session.CreateUpdateSearcher()
        $SearchResult = $Searcher.Search("IsInstalled=0 and IsHidden=0")
        $Updates = $SearchResult.Updates
        if ($Updates.Count -eq 0) {
            Write-Host "No pending updates to install."
            exit 0
        }
        
        $UpdateCollection = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($update in $Updates) {
            if (-not $update.EulaAccepted) {
                Write-Host "Accepting EULA for: $($update.Title)"
                $update.AcceptEula()
            }
            $UpdateCollection.Add($update) | Out-Null
        }
        
        Write-Host "Downloading updates ($($Updates.Count) packages)..."
        $Downloader = $Session.CreateUpdateDownloader()
        $Downloader.Updates = $UpdateCollection
        $DownloadResult = $Downloader.Download()
        
        $InstallCollection = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($update in $Updates) {
            if ($update.IsDownloaded) {
                $InstallCollection.Add($update) | Out-Null
            }
        }
        
        if ($InstallCollection.Count -eq 0) {
            Write-Host "Error: No updates were downloaded."
            exit 2
        }
        
        Write-Host "Installing updates ($($InstallCollection.Count) packages)..."
        $Installer = $Session.CreateUpdateInstaller()
        $Installer.Updates = $InstallCollection
        $InstallResult = $Installer.Install()
        
        Write-Host "Update installation complete."
        if ($InstallResult.RebootRequired) {
            Write-Host "A system reboot is required to finish installation."
            exit 1
        } else {
            exit 0
        }
    } catch {
        Write-Host "Error during Windows Update: $_"
        exit 3
    }
}
elseif ($action -eq 'installwinget') {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    $progressPreference = 'silentlyContinue'
    try {
        Write-Output 'Fetching latest release info...'
        $latest = Invoke-RestMethod -Uri https://api.github.com/repos/microsoft/winget-cli/releases/latest
        $url = ($latest.assets | Where-Object { $_.name -like '*MsixBundle' }).browser_download_url
        Write-Output "Downloading from $url ..."
        Invoke-WebRequest -Uri $url -OutFile "$env:TEMP\winget.msixbundle"
        Write-Output 'Installing bundle...'
        Add-AppxPackage -Path "$env:TEMP\winget.msixbundle"
        Write-Output 'Success.'
    } catch {
        throw $_
    }
}
elseif ($action -eq 'restorepoint') {
    try {
        Write-Host "Verifying System Restore state..."
        $sysDrive = if ($env:SystemDrive) { "$($env:SystemDrive)\" } else { "C:\" }
        Enable-ComputerRestore -Drive $sysDrive -ErrorAction SilentlyContinue
        
        $regPath = "HKLM:\Software\Microsoft\Windows NT\CurrentVersion\SystemRestore"
        $oldVal = (Get-ItemProperty -Path $regPath -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue).SystemRestorePointCreationFrequency
        Set-ItemProperty -Path $regPath -Name SystemRestorePointCreationFrequency -Value 0 -ErrorAction SilentlyContinue | Out-Null
        
        Write-Host "Creating System Restore point (MaintenanceRestorePoint)..."
        Checkpoint-Computer -Description "MaintenanceRestorePoint" -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        
        if ($null -ne $oldVal) {
            Set-ItemProperty -Path $regPath -Name SystemRestorePointCreationFrequency -Value $oldVal -ErrorAction SilentlyContinue | Out-Null
        } else {
            Remove-ItemProperty -Path $regPath -Name SystemRestorePointCreationFrequency -ErrorAction SilentlyContinue | Out-Null
        }
        Write-Host "System Restore point created successfully!"
        exit 0
    } catch {
        Write-Host "Error creating Restore Point: $_"
        exit 1
    }
}
elseif ($action -eq 'rebuildsearch') {
    try {
        Write-Host "Stopping Windows Search service..."
        Stop-Service -Name "wsearch" -Force -ErrorAction Stop
        
        Write-Host "Resetting Search Indexing settings..."
        $regPath = "HKLM:\SOFTWARE\Microsoft\Windows Search"
        Set-ItemProperty -Path $regPath -Name "RebuildIndex" -Value 1 -ErrorAction Stop | Out-Null
        
        Write-Host "Restarting Windows Search service..."
        Start-Service -Name "wsearch" -ErrorAction Stop
        
        Write-Host "Search Index rebuild triggered successfully in the background!"
        exit 0
    } catch {
        Write-Host "Error rebuilding Search Index: $_"
        exit 1
    }
}
elseif ($action -eq 'winget-downloader-view') {
    $userLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
    $path = "$userLocalAppData\Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json"
    if (Test-Path $path) {
        Get-Content -Path $path -Encoding UTF8 -ErrorAction SilentlyContinue
    } else {
        Write-Host "  (No custom settings.json file exists yet at $path - using Winget defaults)"
    }
}
elseif ($action -eq 'winget-downloader-get') {
    $userLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
    $path = "$userLocalAppData\Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json"
    if (Test-Path $path) {
        $lines = (Get-Content -Path $path -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*//' }) -join "`n"
        try {
            $json = ConvertFrom-Json $lines
            if ($json.network.downloader -eq 'wininet') {
                Write-Output "wininet"
            } else {
                Write-Output "default"
            }
        } catch {
            Write-Output "default"
        }
    } else {
        Write-Output "default"
    }
}
elseif ($action -eq 'winget-downloader-set') {
    $val = $query
    $userLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
    $path = "$userLocalAppData\Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json"
    $parent = Split-Path -Path $path
    if (-not (Test-Path $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    $bakPath = "$path.bak"
    if (Test-Path $path) {
        if (-not (Test-Path $bakPath)) {
            Copy-Item -Path $path -Destination $bakPath -Force | Out-Null
        }
    }
    
    $json = $null
    if (Test-Path $path) {
        $lines = (Get-Content -Path $path -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*//' }) -join "`n"
        try {
            $json = ConvertFrom-Json $lines
        } catch {
            $json = $null
        }
    }
    if ($null -eq $json) {
        $json = [PSCustomObject]@{
            '$schema' = 'https://aka.ms/winget-settings.schema.json'
        }
    }
    if ($val -eq 'wininet') {
        if ($null -eq $json.network) {
            $json | Add-Member -MemberType NoteProperty -Name 'network' -Value ([PSCustomObject]@{ 'downloader' = 'wininet' })
        } else {
            if ($null -eq $json.network.downloader) {
                $json.network | Add-Member -MemberType NoteProperty -Name 'downloader' -Value 'wininet'
            } else {
                $json.network.downloader = 'wininet'
            }
        }
    } else {
        if ($null -ne $json.network) {
            if ($null -ne $json.network.downloader) {
                $json.network.downloader = 'default'
            }
        }
    }
    $newText = $json | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($path, $newText, [System.Text.UTF8Encoding]::new($false))
    Write-Host "Winget downloader configured successfully to: $val"
}
elseif ($action -eq 'winget-downloader-revert') {
    $userLocalAppData = if (Test-Path "C:\Users\$trueUser\AppData\Local") { "C:\Users\$trueUser\AppData\Local" } else { $env:LOCALAPPDATA }
    $path = "$userLocalAppData\Packages\Microsoft.DesktopAppInstaller_8wekyb3d8bbwe\LocalState\settings.json"
    $bakPath = "$path.bak"
    if (Test-Path $bakPath) {
        Copy-Item -Path $bakPath -Destination $path -Force | Out-Null
        Write-Host "Winget settings reverted to original from backup."
    } else {
        Write-Host "No backup file found to revert from."
    }
}
elseif ($action -eq 'pin-list') {
    try {
        $pinOut = @(& $wingetPath pin list) | ForEach-Object { ($_ -replace '\x1b\[[0-9;]*[a-zA-Z]', '' -replace '.\x08', '' -replace '\x08', '') -split '[\r\n]+' } | ForEach-Object { $_.TrimEnd() }
        $foundHeader = $false
        $seenSeparator = $false
        $idxId = -1
        $idxVer = -1
        $idxSrc = -1
        $idxPin = -1
        foreach ($line in $pinOut) {
            $t = $line.Trim()
            if ($t -eq '' -or $t -match '^[\-\s\\/|]+$') {
                if ($t.StartsWith('---')) { $seenSeparator = $true }
                continue
            }
            if ($t.StartsWith([char]0x2500)) {
                $seenSeparator = $true
                continue
            }
            $hdrMatch = [regex]::Match($line, '(Name\s+Id|Navn\s+ID|ID\s+Vers|Id\s+Version).*')
            if ($hdrMatch.Success) {
                $foundHeader = $true
                $headerLine = $hdrMatch.Value
                $mId = [regex]::Match($headerLine, '\b(Id|ID)\b')
                if ($mId.Success) { $idxId = $mId.Index }
                $mVer = [regex]::Match($headerLine, '\b(Version|Versjon|Vers|Ver)\b')
                if ($mVer.Success) { $idxVer = $mVer.Index }
                $mSrc = [regex]::Match($headerLine, '\b(Source|Kilde|Kjelde)\b')
                if ($mSrc.Success) { $idxSrc = $mSrc.Index }
                $mPin = [regex]::Match($headerLine, '\b(Pin|Feste)')
                if ($mPin.Success) { $idxPin = $mPin.Index }
                continue
            }
            if ($foundHeader -and $idxId -gt 0) {
                $lineLen = $line.Length
                if ($lineLen -le $idxId) { continue }
                $pinPkgName = $line.Substring(0, [math]::Min($idxId, $lineLen)).Trim()
                $nextAfterId = if ($idxVer -gt $idxId) { $idxVer } elseif ($idxSrc -gt $idxId) { $idxSrc } elseif ($idxPin -gt $idxId) { $idxPin } else { $lineLen }
                $pinPkgId = $line.Substring($idxId, [math]::Min(($nextAfterId - $idxId), ($lineLen - $idxId))).Trim()
                $pinPkgVer = "Pinned"
                if ($idxVer -gt 0 -and $lineLen -gt $idxVer) {
                    $nextAfterVer = if ($idxSrc -gt $idxVer) { $idxSrc } elseif ($idxPin -gt $idxVer) { $idxPin } else { $lineLen }
                    $pinPkgVer = $line.Substring($idxVer, [math]::Min(($nextAfterVer - $idxVer), ($lineLen - $idxVer))).Trim()
                }
                $pinPkgType = "Blocking / Pinned"
                if ($idxPin -gt 0 -and $lineLen -gt $idxPin) {
                    $pinPkgType = $line.Substring($idxPin).Trim()
                }
                if ($pinPkgName -and $pinPkgId -and $pinPkgName -ne 'Name' -and $pinPkgName -ne 'Navn' -and $pinPkgId -ne 'Id' -and $pinPkgId -ne 'ID') {
                    Write-Output ($pinPkgName + '|' + $pinPkgId + '|' + $pinPkgVer + '|' + $pinPkgType)
                }
            } elseif ($seenSeparator) {
                $parts = $t -split '\s+'
                if ($parts.Count -ge 5) {
                    $pinPkgType = $parts[-1].Trim()
                    $pinPkgVer = $parts[-3].Trim()
                    $pinPkgId = $parts[-4].Trim()
                    $pinPkgName = ($parts[0..($parts.Count - 5)] -join ' ').Trim()
                    if ($pinPkgName -and $pinPkgId) {
                        Write-Output ($pinPkgName + '|' + $pinPkgId + '|' + $pinPkgVer + '|' + $pinPkgType)
                    }
                }
            }
        }
    } catch {}
}
elseif ($action -eq 'log-tail') {
    try {
        if ($query -and (Test-Path -LiteralPath $query -PathType Leaf)) {
            $allLines = [System.IO.File]::ReadAllLines($query, [System.Text.UTF8Encoding]::new($false))
            $nonEmpty = @($allLines | Where-Object { $_ -and $_.Trim() -ne '' -and $_ -notmatch '^\s*Property\([SC]\):' })
            if ($nonEmpty.Count -eq 0) {
                $nonEmpty = @($allLines | Where-Object { $_ -and $_.Trim() -ne '' })
            }
            if ($nonEmpty.Count -gt 0) {
                $tail = if ($nonEmpty.Count -gt 15) { $nonEmpty[($nonEmpty.Count - 15)..($nonEmpty.Count - 1)] } else { $nonEmpty }
                Write-Host "  --- Installer Log Excerpt (Last $($tail.Count) relevant lines) ---" -ForegroundColor DarkGray
                foreach ($tl in $tail) {
                    $cleanLine = $tl.TrimEnd()
                    if ($cleanLine.Length -gt 110) { $cleanLine = $cleanLine.Substring(0, 107) + '...' }
                    Write-Host "  $cleanLine" -ForegroundColor Gray
                }
                Write-Host "  ------------------------------------------------" -ForegroundColor DarkGray
            }
        }
    } catch {}
}
elseif ($action -eq 'check-msi-log') {
    try {
        if ($query -and (Test-Path -LiteralPath $query -PathType Leaf)) {
            $allLines = [System.IO.File]::ReadAllLines($query, [System.Text.UTF8Encoding]::new($false))
            $joined = $allLines -join "`n"
            if ($joined -match 'ALLUSERS=1|installed for everyone|installert for alle') {
                Write-Output 'NEEDS_ALLUSERS'
            } elseif ($joined -match 'MsiSystemRebootPending\s*=\s*1') {
                Write-Output 'REBOOT_PENDING'
            } else {
                Write-Output 'NONE'
            }
        } else {
            Write-Output 'NONE'
        }
    } catch {
        Write-Output 'NONE'
    }
}
elseif ($action -eq 'check-running-app') {
    try {
        $appName = if ($env:checkAppName) { $env:checkAppName.Trim() } else { '' }
        $appId = if ($env:checkAppId) { $env:checkAppId.Trim() } else { '' }
        if (-not $appName -and -not $appId) { return }
        if ($appId -match 'WindowsTerminal|9N0DX20HK701|PowerShell|VCRedist|DotNet|EdgeWebView|AppInstaller') { return }
        $candidates = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        if ($appId -and $appId.Contains('.')) {
            $idLeaf = ($appId -split '\.')[-1]
            if ($idLeaf.Length -ge 4) { $candidates.Add($idLeaf) | Out-Null }
        }
        $cleanName = ($appName -replace '\s*\(.*?\)\s*', '' -replace '\s+\d+(\.\d+)*.*$', '').Trim()
        if ($cleanName.Length -ge 4) {
            $candidates.Add($cleanName) | Out-Null
            $noSpace = $cleanName -replace '\s+', ''
            if ($noSpace.Length -ge 4) { $candidates.Add($noSpace) | Out-Null }
        }
        $ignoreProcs = @('explorer', 'cmd', 'powershell', 'pwsh', 'conhost', 'svchost', 'WindowsTerminal', 'OpenConsole', 'System', 'Idle', 'RuntimeBroker', 'SearchHost', 'taskhostw', 'dllhost')
        $runningProcs = @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $ignoreProcs -notcontains $_.ProcessName })
        $matchedProc = $null
        foreach ($cand in $candidates) {
            $m = $runningProcs | Where-Object { $_.ProcessName -eq $cand } | Select-Object -First 1
            if ($m) {
                $matchedProc = $m.ProcessName
                break
            }
        }
        if ($matchedProc) {
            Write-Host "      [WARN] Process '$matchedProc.exe' is currently running. If the update fails due to locked files, close '$appName' and retry." -ForegroundColor Yellow
        }
    } catch {}
}
elseif ($action -eq 'net-status') {
    $prevNetEap = $ErrorActionPreference
    $ErrorActionPreference = 'SilentlyContinue'
    $nAdapter = 'Unknown'
    $nLink = 'N/A'
    $nNicName = 'Unknown'
    $nNicDriver = 'Unknown'
    $nMac = 'Unknown'
    $nDhcp = 'Unknown'
    $nIPv4 = 'None'
    $nGw = 'None'
    $nGwHost = ''
    $nPubIp = ''
    $nPubLoc = ''
    $nDns = 'None'
    $nUpDns = ''
    $nIsp = ''
    $nIPv6 = 'Disabled'
    $nPrioCode = 'Unknown'
    $nPrioState = 'Unknown'
    $nInet = 'Unreachable'
    $nDnsOk = 'Failed'

    try {
        $ifaces = [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object {
            $_.OperationalStatus -eq [System.Net.NetworkInformation.OperationalStatus]::Up -and
            $_.NetworkInterfaceType -ne [System.Net.NetworkInformation.NetworkInterfaceType]::Loopback -and
            $_.NetworkInterfaceType -ne [System.Net.NetworkInformation.NetworkInterfaceType]::Tunnel
        }
        $primary = $null
        foreach ($nic in $ifaces) {
            $ipProps = $nic.GetIPProperties()
            $hasGw = $ipProps.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and $_.Address.ToString() -ne '0.0.0.0' } | Select-Object -First 1
            if ($hasGw) { $primary = $nic; break }
        }
        if (-not $primary) {
            foreach ($nic in $ifaces) {
                $ipProps = $nic.GetIPProperties()
                $hasV4 = $ipProps.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | Select-Object -First 1
                if ($hasV4) { $primary = $nic; break }
            }
        }
        if ($primary) {
            $nAdapter = $primary.Name
            try {
                $macRaw = $primary.GetPhysicalAddress().ToString()
                if ($macRaw -and $macRaw.Length -eq 12) {
                    $nMac = ($macRaw -replace '(.{2})(?=.)', '$1-').ToUpper()
                } elseif ($macRaw) { $nMac = $macRaw }
            } catch {}
            if ($primary.Description) { $nNicName = $primary.Description }
            try {
                $nicGuid = $primary.Id
                Get-ChildItem 'HKLM:\SYSTEM\ControlSet001\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match '^\d{4}$' } | ForEach-Object {
                    try {
                        $np = Get-ItemProperty $_.PSPath -ErrorAction Stop
                        if ($np -and $np.NetCfgInstanceId -eq $nicGuid) {
                            if ($np.DriverDesc) { $nNicName = $np.DriverDesc }
                            if ($np.DriverVersion) {
                                $nNicDriver = if ($np.DriverDate) { "$($np.DriverVersion), $($np.DriverDate)" } else { $np.DriverVersion }
                            }
                        }
                    } catch {}
                }
            } catch {}
            $spd = [int64]$primary.Speed
            if ($spd -ge 1000000000) {
                $gbps = [math]::Round($spd / 1000000000.0, 1).ToString([System.Globalization.CultureInfo]::InvariantCulture)
                $nLink = "$gbps Gbps"
            } elseif ($spd -ge 1000000) {
                $mbps = [math]::Round($spd / 1000000.0, 0).ToString([System.Globalization.CultureInfo]::InvariantCulture)
                $nLink = "$mbps Mbps"
            }
            $ipProps = $primary.GetIPProperties()
            try {
                $v4Props = $ipProps.GetIPv4Properties()
                if ($v4Props) { $nDhcp = if ($v4Props.IsDhcpEnabled) { 'Enabled' } else { 'Static' } }
            } catch {}
            $v4Addr = $ipProps.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork } | Select-Object -First 1
            if ($v4Addr) { $nIPv4 = $v4Addr.Address.ToString() }
            $gwAddr = $ipProps.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetwork -and $_.Address.ToString() -ne '0.0.0.0' } | Select-Object -First 1
            if ($gwAddr) {
                $nGw = $gwAddr.Address.ToString()
                try {
                    $gwEntry = [System.Net.Dns]::GetHostEntry($nGw)
                    if ($gwEntry -and $gwEntry.HostName -and $gwEntry.HostName -ne $nGw) {
                        $nGwHost = $gwEntry.HostName.TrimEnd('.')
                    }
                } catch {}
            }
            $dnsList = @($ipProps.DnsAddresses | ForEach-Object { $_.ToString() } | Where-Object { $_ -notmatch '^fec0:' } | Select-Object -First 2)
            if ($dnsList.Count -gt 0) { $nDns = $dnsList -join ', ' }
            $v6Global = $ipProps.UnicastAddresses | Where-Object {
                $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6 -and
                -not $_.Address.IsIPv6LinkLocal -and
                -not $_.Address.IsIPv6SiteLocal
            } | Select-Object -First 1
            $v6Any = $ipProps.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq [System.Net.Sockets.AddressFamily]::InterNetworkV6 } | Select-Object -First 1
            if ($v6Global) { $nIPv6 = 'Global Active' }
            elseif ($v6Any) { $nIPv6 = 'Link-Local Only' }
            else { $nIPv6 = 'Disabled' }
        }
    } catch {}

    try {
        $ppOut = @(& netsh interface ipv6 show prefixpolicies 2>$null)
        foreach ($ppLine in $ppOut) {
            $pt = $ppLine.Trim()
            if ($pt -match '^(\d+)\s+(\d+)\s+::ffff:0:0/96$') {
                $prec = [int]$matches[1]
                $lbl = [int]$matches[2]
                $nPrioCode = "$prec / Label $lbl"
                $nPrioState = if ($prec -ge 50) { 'IPv4' } else { 'Default' }
                break
            }
        }
    } catch {}

    try {
        $pinger = New-Object System.Net.NetworkInformation.Ping
        $reply = $pinger.Send('1.1.1.1', 500)
        if ($reply -and $reply.Status -eq [System.Net.NetworkInformation.IPStatus]::Success) {
            $nInet = "Reachable ($($reply.RoundtripTime) ms)"
        }
    } catch {}
    try {
        $addrs = [System.Net.Dns]::GetHostAddresses('one.one.one.one')
        if ($addrs -and $addrs.Count -gt 0) { $nDnsOk = 'OK' }
    } catch {}
    if ($nDnsOk -eq 'OK') {
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            $pubInfo = Invoke-RestMethod -Uri "https://ipinfo.io/json" -TimeoutSec 2 -ErrorAction Stop
            if ($pubInfo) {
                if ($pubInfo.ip) { $nPubIp = $pubInfo.ip.Trim() }
                $locParts = @()
                if ($pubInfo.city) { $locParts += $pubInfo.city.Trim() }
                if ($pubInfo.region) { $locParts += $pubInfo.region.Trim() }
                if ($pubInfo.country) { $locParts += $pubInfo.country.Trim() }
                if ($locParts.Count -gt 0) { $nPubLoc = $locParts -join ', ' }
            }
        } catch {}
        try {
            $txtRecs = Resolve-DnsName -Name 'whoami.ds.akahelp.net' -Type TXT -DnsOnly -ErrorAction Stop
            foreach ($rec in $txtRecs) {
                foreach ($s in $rec.Strings) {
                    if ($s -match '^\d{1,3}(\.\d{1,3}){3}$' -or $s -match '^[0-9a-fA-F:]+:[0-9a-fA-F:]+$') {
                        $nUpDns = $s
                        break
                    }
                }
                if ($nUpDns) { break }
            }
        } catch {}
        if ($nUpDns) {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
                $ipInfo = Invoke-RestMethod -Uri "https://ipinfo.io/$nUpDns/json" -TimeoutSec 2 -ErrorAction Stop
                if ($ipInfo) {
                    $orgPart = if ($ipInfo.org) { ($ipInfo.org -replace '^AS\d+\s+', '').Trim() } else { '' }
                    $ccPart = if ($ipInfo.country) { $ipInfo.country.Trim() } else { '' }
                    if ($orgPart -and $ccPart) { $nIsp = "$orgPart, $ccPart" }
                    elseif ($orgPart) { $nIsp = $orgPart }
                    elseif ($ccPart) { $nIsp = $ccPart }
                }
            } catch {}
        }
    }

    Write-Output ('NetAdapter=' + $nAdapter)
    Write-Output ('NetLink=' + $nLink)
    Write-Output ('NetNicName=' + $nNicName)
    Write-Output ('NetNicDriver=' + $nNicDriver)
    Write-Output ('NetMac=' + $nMac)
    Write-Output ('NetDhcp=' + $nDhcp)
    Write-Output ('NetIPv4=' + $nIPv4)
    Write-Output ('NetGw=' + $nGw)
    Write-Output ('NetGwHost=' + $nGwHost)
    Write-Output ('NetPubIp=' + $nPubIp)
    Write-Output ('NetPubLoc=' + $nPubLoc)
    Write-Output ('NetDns=' + $nDns)
    Write-Output ('NetUpDns=' + $nUpDns)
    Write-Output ('NetIsp=' + $nIsp)
    Write-Output ('NetIPv6=' + $nIPv6)
    Write-Output ('NetPrioCode=' + $nPrioCode)
    Write-Output ('NetPrioState=' + $nPrioState)
    Write-Output ('NetInet=' + $nInet)
    Write-Output ('NetDnsOk=' + $nDnsOk)
    $ErrorActionPreference = $prevNetEap
}
elseif ($action -eq 'net-prefix-set') {
    $precVal = if ($query -eq 'ipv4') { '60' } else { '35' }
    $netshVerb = 'set'
    try {
        $ppCheck = @(& netsh interface ipv6 show prefixpolicies 2>$null)
        $hasMapped = $false
        foreach ($l in $ppCheck) {
            if ($l.Trim() -match '^\d+\s+\d+\s+::ffff:0:0/96$') { $hasMapped = $true; break }
        }
        if (-not $hasMapped) { $netshVerb = 'add' }
    } catch {}
    $argStr = "interface ipv6 $netshVerb prefixpolicy ::ffff:0:0/96 $precVal 4"
    try {
        if ($isAdmin) {
            & netsh interface ipv6 $netshVerb prefixpolicy ::ffff:0:0/96 $precVal 4 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) { Write-Output 'OK' } else { Write-Output "ExitCode:$LASTEXITCODE" }
        } else {
            $proc = Start-Process -FilePath 'netsh.exe' -ArgumentList $argStr -Verb RunAs -WindowStyle Hidden -Wait -PassThru -ErrorAction Stop
            if ($proc -and $proc.ExitCode -eq 0) { Write-Output 'OK' } else { Write-Output "ExitCode:$($proc.ExitCode)" }
        }
    } catch [System.ComponentModel.Win32Exception] {
        if ($_.Exception.NativeErrorCode -eq 1223) { Write-Output 'CANCELLED' } else { Write-Output "Error:$($_.Exception.NativeErrorCode)" }
    } catch {
        Write-Output "Error:$($_.Exception.Message)"
    }
}
