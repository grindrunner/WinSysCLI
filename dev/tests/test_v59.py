import os
import re
import sys

def test_v59_enhancements():
    batch_file = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "winsyscli.bat")
    print("Testing v5.9 enhancements in " + batch_file + "...")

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
    assert (":: Version: 5.9" in batch_part or ":: Version: 6.0" in batch_part), "Missing :: Version: 5.9/6.0"
    assert ('set "appVersion=5.9"' in batch_part or 'set "appVersion=6.0"' in batch_part), 'Missing set "appVersion=5.9/6.0"'
    print("[PASS] Version 5.9 declared in header and appVersion variable.")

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
    assert "ReBAR:" in main_block and "!ReBARStatus!" in main_block, "Missing ReBAR on Graphics Card row"
    assert "HDR:" in main_block and "!HDRStatus!" in main_block and "Mouse Accel:" in main_block and "!MouseAccelDisplay!" in main_block, "Missing HDR and Mouse Accel on Display Output row"
    assert 'if "!MouseAccelStatus!"=="Enabled" set "MouseAccelDisplay=%RED%Enabled%RESET%"' in batch_part, "Missing RED highlight for Enabled Mouse Acceleration"
    assert "Control Panel\\Mouse" in ps_part and "MouseSpeed" in ps_part, "Missing MouseSpeed registry check in PS_SCRIPT"
    assert "::: STATUS AND METADATA :::" in main_block and "::: SYSTEM SPECIFICATIONS :::" in main_block and "::: ACTIONABLE UTILITIES :::" in main_block, "Missing integrated section headers in :mainMenu"
    assert ":relaunchAdmin" in main_block, "Missing :relaunchAdmin subroutine"
    main_echo_count = sum(1 for l in main_block.split("\n:relaunchAdmin")[0].splitlines() if l.strip().startswith("echo"))
    assert main_echo_count <= 25, f"Expected compact :mainMenu (<=25 echo statements), found {main_echo_count}"
    print(f"[PASS] Compact Main Menu ({main_echo_count} echo lines), ReBAR on Graphics Card, HDR on Display Output, [R]/[E]/[0], and %SystemDrive% verified.")

    # 6. Option 1 (Installed Software) enhancements: [G] Grid View, repeated footer header, 101-char border, input sanitization
    pos_inst = batch_part.find("\n:listInstalledMenu")
    pos_search = batch_part.find("\n:searchSoftwareMenu", pos_inst)
    inst_block = batch_part[pos_inst:pos_search]
    assert 'if /i "!filterQuery!"=="G" goto :listInstalledGrid' in inst_block, "Missing [G] Grid View route in :listInstalledMenu"
    assert 'if /i "!cleanChoice!"=="G" (' in inst_block, "Missing [G] Grid View route in :displayInstalledResults"
    assert "if !installedCount! gtr 25 (" in inst_block, "Missing repeated footer header check for >25 items in :displayInstalledResults"
    assert "=====================================================================================================" in inst_block, "Missing 101-char border in :displayInstalledResults"
    assert "$query -replace '[^a-zA-Z0-9\\s._\\-:+*?]'" in ps_part, "Missing filterQuery sanitization in PS_SCRIPT"
    print("[PASS] Option 1 [G] Grid View, repeated table header, 101-char borders, and filter sanitization verified.")

    # 7. Option 2 (Updates) enhancements: [U] Toggle User-Scoped Packages in Admin mode
    pos_outdated = batch_part.find("\n:listOutdated")
    pos_perform = batch_part.find("\n:performUpdates", pos_outdated)
    outdated_menu_block = batch_part[pos_outdated:pos_perform]
    assert "[U]" in outdated_menu_block, "Missing [U] option in :listOutdated"
    assert "includeUserScopeAdmin" in outdated_menu_block, "Missing includeUserScopeAdmin toggle in :listOutdated"
    assert "$env:includeUserScopeAdmin -ne '1'" in ps_part, "Missing $env:includeUserScopeAdmin check in PS_SCRIPT outdated action"
    print("[PASS] Option 2 [U] Admin User-Scope toggle wired between Batch and PS_SCRIPT.")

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

    print("\nALL V5.9 VERIFICATION CHECKS PASSED!")

if __name__ == "__main__":
    test_v59_enhancements()
