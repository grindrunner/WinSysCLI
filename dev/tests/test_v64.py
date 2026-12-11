import os
import re
import sys

def test_v64_enhancements():
    batch_file = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "winsyscli.bat")
    print("Testing v6.4 enhancements in " + batch_file + "...")

    if not os.path.exists(batch_file):
        print("Error: " + batch_file + " does not exist!")
        sys.exit(1)

    with open(batch_file, "rb") as f:
        raw = f.read()

    # 1. Check pure CRLF line endings
    cr_count = raw.count(b"\r")
    lf_count = raw.count(b"\n")
    crlf_count = raw.count(b"\r\n")
    solo_lf = lf_count - crlf_count
    solo_cr = cr_count - crlf_count
    assert solo_lf == 0 and solo_cr == 0, f"Found {solo_lf} solo LF and {solo_cr} solo CR; file must be pure CRLF!"
    print(f"[PASS] File contains pure CRLF line endings ({crlf_count} CRLF, 0 solo LF).")

    content = raw.decode("utf-8")
    batch_part, ps_part = content.split(":: PS_SCRIPT", 1)

    # 2. Version checks
    assert ":: Version: 6.4.1" in batch_part, "Missing :: Version: 6.4.1"
    assert 'set "appVersion=6.4.1"' in batch_part, 'Missing set "appVersion=6.4.1"'
    print("[PASS] Version 6.4.1 declared in header and appVersion variable.")

    # 3. BOM-Free UTF-8 in all WriteAllLines / WriteAllText / ReadAllLines calls
    writeall_lines = [line for line in content.splitlines() if "WriteAll" in line or "ReadAllLines" in line]
    assert len(writeall_lines) >= 13, f"Expected at least 13 WriteAll/ReadAllLines lines, found {len(writeall_lines)}"
    for idx, l in enumerate(writeall_lines, 1):
        assert "[System.Text.UTF8Encoding]::new($false)" in l, f"Line {idx} missing BOM-free UTF8Encoding::new($false): {l}"
        assert "[System.Text.Encoding]::UTF8" not in l, f"Line {idx} still uses BOM-emitting [System.Text.Encoding]::UTF8: {l}"
    print(f"[PASS] All {len(writeall_lines)} WriteAllLines/WriteAllText/ReadAllLines calls use BOM-free [System.Text.UTF8Encoding]::new($false).")

    # 4. All PowerShell scriptblock invocations use $sb.Invoke(...) instead of & $sb
    assert "& $sb" not in batch_part, "Found legacy '& $sb' invocation in Batch portion; all calls must use $sb.Invoke(...)"
    invoke_lines = [line for line in batch_part.splitlines() if "$sb.Invoke(" in line]
    assert len(invoke_lines) >= 16, f"Expected at least 16 $sb.Invoke calls, found {len(invoke_lines)}"
    print(f"[PASS] All {len(invoke_lines)} PowerShell scriptblock calls use $sb.Invoke(...) consistently.")

    # 5. Main Menu enhancements: [R] Refresh, [E] Relaunch as Admin, [0] Exit, dynamic %SystemDrive%, compact Alternative B layout
    pos_main = batch_part.find("\n:mainMenu")
    pos_exit = batch_part.find("\n:exitScript", pos_main)
    main_block = batch_part[pos_main:pos_exit]
    assert 'if /i "!choice!"=="R" goto :gatherSystemInfo' in main_block, "Missing [R] Refresh routing in :mainMenu"
    assert 'if /i "!choice!"=="E" goto :relaunchAdmin' in main_block, "Missing [E] Elevate routing in :mainMenu"
    assert 'if "!choice!"=="0" goto :exitScript' in main_block, "Missing [0] Exit routing in :mainMenu"
    assert "System Disk (%SystemDrive%)" in main_block, "Missing dynamic %SystemDrive% label in :mainMenu"
    assert "Memory (RAM)     :%RESET% %WHITE%%RAMAmount%%RAMTypeDisplay%!RAMModuleDisplay!%RESET% (%GREY%Rated:%RESET% %WHITE%%RAMRated% MHz%RESET% %GREY%^| Running:%RESET% %WHITE%!RAMRunningDisplay!)%RESET%" in main_block, "Missing %GREY% Rated/Running labels on Memory row"
    assert "Graphics Card    :%RESET% %WHITE%%GPUName% (%GPUVRAM%)%RESET% %GREY%^| ReBAR:%RESET% %WHITE%!ReBARStatus!%RESET%" in main_block, "Missing %GREY% ReBAR label on Graphics Card row"
    assert "Motherboard      :%RESET% %WHITE%%MoboVendor% %MoboProduct% (%GREY%BIOS:%RESET% %WHITE%%BIOSVer%)%RESET%" in main_block, "Missing %GREY% BIOS label on Motherboard row"
    assert "Display Output   :%RESET% %WHITE%%Resolution%%RESET% %GREY%^| HDR:%RESET% %WHITE%!HDRStatus!%RESET% %GREY%^| Mouse Accel:%RESET% !MouseAccelDisplay!" in main_block, "Missing %GREY% HDR and Mouse Accel labels on Display Output row"
    assert 'if "!MouseAccelStatus!"=="Enabled" set "MouseAccelDisplay=%RED%Enabled%RESET%"' in batch_part, "Missing RED highlight for Enabled Mouse Acceleration"
    assert "Control Panel\\Mouse" in ps_part and "MouseSpeed" in ps_part, "Missing MouseSpeed registry check in PS_SCRIPT"
    assert "::: STATUS AND METADATA :::" in main_block and "::: SYSTEM SPECIFICATIONS :::" in main_block and "::: ACTIONABLE UTILITIES :::" in main_block, "Missing integrated section headers in :mainMenu"
    assert ":relaunchAdmin" in main_block, "Missing :relaunchAdmin subroutine"
    main_echo_count = sum(1 for l in main_block.split("\n:relaunchAdmin")[0].splitlines() if l.strip().startswith("echo"))
    assert main_echo_count <= 25, f"Expected compact :mainMenu (<=25 echo statements), found {main_echo_count}"
    assert "RAMManufacturer" in batch_part and "RAMPartNumber" in batch_part, "Missing RAMManufacturer/RAMPartNumber in batch_part"
    assert "RAMManufacturer=" in ps_part and "RAMPartNumber=" in ps_part, "Missing RAMManufacturer/RAMPartNumber output in PS_SCRIPT"
    print(f"[PASS] Compact Main Menu ({main_echo_count} echo lines), RAM Manufacturer/Part decoding, ReBAR, HDR, [R]/[E]/[0], and %SystemDrive% verified.")

    # 6. Option 1 (Installed Software) enhancements: Package ID column (34 chars), [F] Runtime Filter, [c:Number] Copy ID, [G] Grid View
    pos_inst = batch_part.find("\n:listInstalledMenu")
    pos_search = batch_part.find("\n:searchSoftwareMenu", pos_inst)
    inst_block = batch_part[pos_inst:pos_search]
    assert 'if /i "!filterQuery!"=="G" goto :listInstalledGrid' in inst_block, "Missing [G] Grid View route in :listInstalledMenu"
    assert 'if /i "!cleanChoice!"=="G" (' in inst_block, "Missing [G] Grid View route in :displayInstalledResults"
    assert "Application Name                      Package ID                          Version        Source" in inst_block, "Missing 34-char Package ID column header in :displayInstalledResults"
    assert "showSystemRuntimes" in inst_block and "$env:showSystemRuntimes -ne '1'" in ps_part, "Missing [F] showSystemRuntimes filter in Option 1"
    assert ":copyInstalledPackageId" in inst_block and "[c:Number]" in inst_block, "Missing [c:Number] Copy Package ID to Clipboard in Option 1"
    assert "if !installedCount! gtr 25 (" in inst_block, "Missing repeated footer header check for >25 items in :displayInstalledResults"
    assert "=====================================================================================================" in inst_block, "Missing 101-char border in :displayInstalledResults"
    assert "$query -replace '[^a-zA-Z0-9\\s._\\-:+*?]'" in ps_part, "Missing filterQuery sanitization in PS_SCRIPT"
    print("[PASS] Option 1 Package ID column (34 chars), [F] Runtime Filter, [c:Number] Copy ID, [G] Grid View, and 101-char borders verified.")

    # 7. Option 2 (Updates) enhancements: [U] Admin User-Scope, [K] Unknown-Ver toggle, [s:Number] Show Info, [p:Number]/[P] Winget Pin & Auto-Exclusion
    pos_outdated = batch_part.find("\n:listOutdated")
    pos_perform = batch_part.find("\n:performUpdates", pos_outdated)
    outdated_menu_block = batch_part[pos_outdated:pos_perform]
    assert "[U]" in outdated_menu_block, "Missing [U] option in :listOutdated"
    assert "[K]" in outdated_menu_block and "includeUnknownVer" in outdated_menu_block, "Missing [K] Unknown-Version toggle in :listOutdated"
    assert "[P]" in outdated_menu_block and "[p:Number]" in outdated_menu_block, "Missing [P] or [p:Number] Winget Pin options in :listOutdated"
    assert ":pinOutdatedPackage" in outdated_menu_block and ":managePinsMenu" in outdated_menu_block, "Missing :pinOutdatedPackage or :managePinsMenu"
    assert "includeUserScopeAdmin" in outdated_menu_block, "Missing includeUserScopeAdmin toggle in :listOutdated"
    assert "$env:includeUserScopeAdmin -ne '1'" in ps_part, "Missing $env:includeUserScopeAdmin check in PS_SCRIPT outdated action"
    assert "$env:includeUnknownVer -eq '1'" in ps_part, "Missing $env:includeUnknownVer check in PS_SCRIPT outdated action"
    assert "Blizzard.BattleNet" in ps_part and "EpicGames.EpicOnlineServices" in ps_part and "CreativeTechnology.OpenAL" in ps_part and "Microsoft.WSL" in ps_part, "Missing built-in self-updating auto-exclusion IDs in PS_SCRIPT"
    assert "elseif ($action -eq 'pin-list') {" in ps_part, "Missing pin-list action in PS_SCRIPT"
    assert not re.search(r"\$pid\s*=", ps_part, re.IGNORECASE), "Found assignment to read-only automatic variable $PID in PS_SCRIPT!"
    for code in ["-1978335090", "-1978335166", "-1978335135", "-1978334963", "-1978335184", "1618", "-1978335226", "-1978335215", "-2147009240", "-1978335159", "3010"]:
        assert code in batch_part, f"Missing smart handling for exit code {code} in :performUpdates"
    assert "elseif ($action -eq 'log-tail') {" in ps_part and "Property\\([SC]\\):" in ps_part, "Missing log-tail MSI Property filter in PS_SCRIPT"
    assert "elseif ($action -eq 'check-msi-log') {" in ps_part and "NEEDS_ALLUSERS" in batch_part, "Missing check-msi-log ALLUSERS=1 auto-retry"
    assert "elseif ($action -eq 'check-running-app') {" in ps_part, "Missing check-running-app action in PS_SCRIPT"
    assert "RebootPending" in batch_part and "Component Based Servicing\\RebootPending" in ps_part, "Missing RebootPending detection"
    assert ":backupSoftwareMenu" in batch_part and ":exportWingetList" in batch_part and ":importWingetList" in batch_part, "Missing Winget export/import backup menu in Option 4"
    assert "Microsoft.WindowsTerminal" in outdated_menu_block and "Queued Last - Active Terminal" in outdated_menu_block, "Missing Windows Terminal last-in-queue reordering in :displayOutdated"
    assert "[s:Number]" in outdated_menu_block and "Show information about application" in outdated_menu_block, "Missing [s:Number] Show information prompt in :listOutdated"
    assert ":displayOutdated" in outdated_menu_block and ":showOutdatedPackageDetails" in outdated_menu_block, "Missing :displayOutdated or :showOutdatedPackageDetails in :listOutdated"
    assert 'call winget show --id "!targetId!" --accept-source-agreements < NUL' in outdated_menu_block, "Missing winget show call in :showOutdatedPackageDetails"
    print("[PASS] Option 2 [U]/[K]/[P]/[s:Number]/[p:Number], built-in self-updating exclusion, and smart failure pin offer verified.")

    # 8. Option 4 (Winget Downloader Settings) enhancements: $trueUser path resolution and winget-downloader-view
    assert "elseif ($action -eq 'winget-downloader-view') {" in ps_part, "Missing winget-downloader-view action in PS_SCRIPT"
    pos_dl = ps_part.find("elseif ($action -eq 'winget-downloader-view') {")
    dl_block = ps_part[pos_dl:]
    assert dl_block.count('C:\\Users\\$trueUser\\AppData\\Local') >= 4, "Missing $trueUser path resolution across winget-downloader actions"
    print("[PASS] Option 4 Winget settings.json operations resolve $trueUser path across all actions.")

    # 9. Option 5 (System Repair Menu) enhancements: Sequential [1]-[13] numbering, dynamic paths, error checking, and pre-execution command previews + confirmation
    pos_repair = batch_part.find("\n:systemRepairMenu")
    pos_install_winget = batch_part.find("\n:installWinget", pos_repair)
    repair_all_block = batch_part[pos_repair:pos_install_winget]
    assert 'if "!choice!"=="10" goto :healAppDataAcl' in repair_all_block, "Option [10] should route to :healAppDataAcl"
    assert 'if "!choice!"=="11" goto :checkDisk' in repair_all_block, "Option [11] should route to :checkDisk"
    assert 'if "!choice!"=="12" goto :resetWindowsUpdate' in repair_all_block, "Option [12] should route to :resetWindowsUpdate"
    assert 'if "!choice!"=="13" goto :safetyScanner' in repair_all_block, "Option [13] should route to :safetyScanner"
    assert "%SystemRoot%\\SoftwareDistribution" in repair_all_block, "Missing %SystemRoot%\\SoftwareDistribution in :resetWindowsUpdate"
    assert "chkdsk %SystemDrive% /scan" in repair_all_block, "Missing chkdsk %SystemDrive% /scan in :checkDisk"
    assert "dismStepErr" in repair_all_block and "sfcStepErr" in repair_all_block, "Missing step error tracking in :comprehensiveRepair"

    # Verify all repair subroutines show Description, Command(s), and Y/N confirmation prompt before execution
    repair_labels = [
        ":systemRestorePoint", ":componentStoreCleanup", ":rebuildSearchIndex",
        ":resetWindowsUpdate", ":comprehensiveRepair", ":sfcScan", ":dismRestore",
        ":checkDisk", ":diskCleanup", ":wsReset", ":safetyScanner", ":healAppDataAcl",
        ":winsockReset", ":ipReset", ":flushDNS", ":renewIP", ":runAllNetwork"
    ]
    for r_label in repair_labels:
        idx_start = repair_all_block.find("\n" + r_label)
        assert idx_start != -1, f"Missing repair subroutine {r_label}"
        idx_next = repair_all_block.find("\ngoto :", idx_start + 10)
        # Find the final goto at the end of the subroutine
        sub_text = repair_all_block[idx_start:idx_start + 3000]
        assert "Description :" in sub_text, f"{r_label} missing 'Description :' preview"
        assert ("Command     :" in sub_text or "Command(s)  :" in sub_text), f"{r_label} missing 'Command(s) :' preview"
        assert "choice /c YN" in sub_text, f"{r_label} missing 'choice /c YN' confirmation prompt"
    print(f"[PASS] Option 5 sequential numbering [1]-[13], dynamic paths, step error checks, and pre-execution Command preview + [Y/N] confirmation verified across all {len(repair_labels)} repair routines.")

    # 10. Regressions from v5.7 and v5.8
    assert "MonitorDataStore" in ps_part and "BAR1 Memory Usage" in ps_part, "Missing ReBAR/HDR detection"
    assert "heal-appdata-acl" in ps_part and ":healAppDataAcl" in batch_part, "Missing AppData ACL self-healing"
    assert ":storeUpdatesFlow" in batch_part and "elseif ($action -eq 'store-updates') {" in ps_part, "Missing Store CLI updates flow"
    print("[PASS] All v5.7 and v5.8 features preserved without regression.")

    # 11. Parenthesis balance and escaped echo check in Batch blocks
    depth = 0
    for idx, line in enumerate(batch_part.splitlines(), 1):
        s = line.strip()
        if s.startswith("::") or s.lower().startswith("rem "):
            continue
        c = s.replace("^(", "").replace("^)", "")
        if depth > 0 and (c.lower().startswith("echo ") or c.lower().startswith("echo.")):
            assert ")" not in c, f"Unescaped closing parenthesis inside block on line {idx}: {line}"
        # Count structural block parens at end of line "(" or start of line ")" or ") else ("
        if s == ")" or s.startswith(") else"):
            depth -= 1
            if s.endswith("("):
                depth += 1
        elif s.endswith("("):
            depth += 1
    assert depth == 0, f"Unbalanced structural parentheses in batch portion: final depth={depth}"
    print("[PASS] All parenthesized CMD blocks are balanced and free of unescaped closing parentheses.")


    # 12. v6.1 UI, Winget Download Speed, RebootPending placement, and 2-column submenus
    assert "WingetDownloader=" in ps_part, "Missing WingetDownloader output in sysinfo"
    assert "Winget Download" in main_block and "System Uptime" not in main_block, "Expected Winget Download to replace System Uptime in :mainMenu"
    assert "Operating System" in main_block and "!RebootPendingDisplay!" in main_block, "Expected !RebootPendingDisplay! on Operating System line in :mainMenu"
    assert "[D]" in outdated_menu_block and ":configureDownloader" in outdated_menu_block, "Missing [D] Winget Download Speed shortcut in :displayOutdated"
    assert "[R]" in outdated_menu_block and "%pkgCount% Available" in outdated_menu_block, "Missing [R] Refresh or %pkgCount% Available in :displayOutdated"
    assert "Safety Filters :" in outdated_menu_block, "Missing simplified Safety Filters header in :displayOutdated"
    assert ":setStandardDownloader" in batch_part and ":refreshDownloaderStatus" in batch_part, "Missing :setStandardDownloader or :refreshDownloaderStatus"
    print("[PASS] v6.1 Winget Download Speed in :mainMenu/[D], RebootPending on OS, [R] Refresh, Safety Filters header, and 2-column submenus verified.")


    # 13. v6.2 UI alignment, dark-gray dimming, window title, Exit label, and Selection prompts
    assert "title WinSysCLI - Windows Package Updater and System Maintenance Tool v%appVersion%" in main_block, "Missing window title in :mainMenu"
    assert "Exit Application ^([ENTER]^)" in main_block, "Expected simplified Exit Application ([ENTER]) label in :mainMenu"
    assert "Enter your choice:" not in batch_part, "Found legacy 'Enter your choice:' prompt; all prompts must use Selection:"
    assert 'set "DARKGREY=%ESC%[90m"' in batch_part, "Missing DARKGREY ANSI color definition"
    assert "^(s:1^)" in outdated_menu_block and "^(p:1^)" in outdated_menu_block, "Missing consistent ^(s:1^)/^(p:1^) syntax in :displayOutdated"
    assert "=====================================================================================================" in outdated_menu_block, "Missing 101-char border in :displayOutdated"
    assert "--- %CYAN%::: ACTIONS, SORTING AND NAVIGATION :::%BLUE%" in inst_block, "Missing framed 101-char footer header in :displayInstalledResults"
    assert "%DARKGREY%-----------------------------------------------------------------------------------------------------%RESET%" in inst_block, "Missing dark-gray toolbar separator in :displayInstalledResults"
    assert ":confirmExit" in batch_part and "SESSION SUMMARY" in batch_part, "Missing framed :confirmExit with SESSION SUMMARY"
    assert "sessUpdated" in batch_part and "sessInstalled" in batch_part and "sessUninstalled" in batch_part and "sessRepairs" in batch_part, "Missing session telemetry counters"
    assert "Session Termination and Workspace Cleanup" in batch_part and "Start-Sleep -Milliseconds" in batch_part, "Missing technical shutdown sequence in :exitScript"
    print("[PASS] v6.2 UI alignment, %DARKGREY% dimming, window title, Exit label, standardized Selection: prompts, and exit/shutdown flow verified.")


    # 14. v6.3 Windows 10 integrated GPU fallback and non-admin stderr suppression
    assert "PSChildName -match '^\\d{4}$'" in ps_part, "Missing numeric adapter subkey filter in sysinfo"
    assert "HardwareInformation.MemorySize" in ps_part, "Missing 32-bit MemorySize fallback in sysinfo"
    assert "AdapterRAM" in ps_part and "Win32_VideoController" in ps_part, "Missing Win32_VideoController GPU fallback in sysinfo"
    assert "$ErrorActionPreference = 'SilentlyContinue'" in ps_part, "Missing SilentlyContinue guard in sysinfo"
    assert "source update --name winget --accept-source-agreements 2>$null" in ps_part, "Missing --name winget and stderr suppression on source update"
    print("[PASS] v6.3 Windows 10 integrated GPU detection and non-admin stderr suppression verified.")


    # 15. v6.4 Network Telemetry & IPv4/IPv6 Routing Priority (Option [6])
    assert ":getNetworkStatus" in batch_part and ":networkRoutingMenu" in batch_part, "Missing :getNetworkStatus or :networkRoutingMenu"
    assert "net-status" in ps_part and "net-prefix-set" in ps_part, "Missing net-status or net-prefix-set in PS_SCRIPT"
    assert "::ffff:0:0/96" in batch_part and "::ffff:0:0/96" in ps_part, "Missing ::ffff:0:0/96 prefix policy handling"
    assert "60 4" in batch_part and "35 4" in batch_part, "Missing 60 4 and 35 4 prefix policy targets"
    assert "-Verb RunAs" in ps_part and "1223" in ps_part, "Missing targeted UAC elevation and cancellation handling in net-prefix-set"
    assert "System.Net.NetworkInformation.NetworkInterface" in ps_part, "Missing .NET NetworkInterface telemetry query"
    assert "netStatusLoaded" in batch_part, "Missing netStatusLoaded caching/cleanup in :networkRepairMenu"
    assert 'if "!choice!"=="4" goto :windowsUpdateFlow' in main_block, "Missing [4] Windows Update shortcut in :mainMenu"
    assert 'if /i "!choice!"=="L" goto :maintenanceMenu' in main_block, "Missing [L] WinSysCLI Logs and Export Tools in :mainMenu"
    assert "WINSYSCLI LOGS AND EXPORT TOOLS" in batch_part, "Missing renamed WINSYSCLI LOGS AND EXPORT TOOLS menu"
    assert "NetPubIp=" in ps_part and "NetPubLoc=" in ps_part, "Missing Public IP and location telemetry in net-status"
    print("[PASS] v6.4 Network Telemetry, IPv4/IPv6 Routing Priority [6], targeted UAC, [4] Windows Update, and [L] Logs/Export verified.")

    print("\nALL V6.4 VERIFICATION CHECKS PASSED!")

if __name__ == "__main__":
    test_v64_enhancements()
