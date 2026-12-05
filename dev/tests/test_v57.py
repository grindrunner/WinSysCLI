import os
import sys

def test_v57_enhancements():
    batch_file = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(__file__))), "winsyscli.bat")
    print("Testing v5.7 enhancements in " + batch_file + "...")
    
    if not os.path.exists(batch_file):
        print("Error: " + batch_file + " does not exist!")
        sys.exit(1)
        
    with open(batch_file, "rb") as f:
        raw = f.read()
        
    # Check CRLF
    cr_count = raw.count(b"\r")
    lf_count = raw.count(b"\n")
    crlf_count = raw.count(b"\r\n")
    solo_lf = lf_count - crlf_count
    assert solo_lf == 0, "Found " + str(solo_lf) + " solo LF line endings; file must be pure CRLF!"
    print("[PASS] File contains pure CRLF line endings (" + str(crlf_count) + " CRLF, 0 solo LF).")
    
    content = raw.decode("utf-8")
        
    # 1. Version checks
    assert ":: Version: 5.7" in content, "Missing :: Version: 5.7"
    assert 'set "appVersion=5.7"' in content, 'Missing set "appVersion=5.7"'
    print("[PASS] Version 5.7 declared in header and appVersion variable.")
    
    # 2. UTF-8 Encoding in WriteAllLines/WriteAllText
    writeall_lines = [line for line in content.splitlines() if "WriteAll" in line]
    assert len(writeall_lines) >= 10, "Expected at least 10 WriteAll lines, found " + str(len(writeall_lines))
    for idx, l in enumerate(writeall_lines, 1):
        assert "[System.Text.Encoding]::UTF8" in l, "WriteAll line " + str(idx) + " missing UTF8 encoding: " + l
    print("[PASS] All " + str(len(writeall_lines)) + " WriteAllLines and WriteAllText calls explicitly use [System.Text.Encoding]::UTF8.")
    
    # 3. heal-appdata-acl action in PS_SCRIPT
    assert "elseif ($action -eq 'heal-appdata-acl') {" in content, "Missing heal-appdata-acl action in PS_SCRIPT"
    assert "*S-1-15-2-1" in content, "Missing *S-1-15-2-1 ALL APPLICATION PACKAGES SID"
    assert "S-1-5-32-544" in content, "Missing S-1-5-32-544 Administrators SID"
    assert "S-1-5-18" in content, "Missing S-1-5-18 SYSTEM SID"
    assert "Antigravity" in content and "ElevatedDiagnostics" in content, "Missing protected directory exclusion filter"
    assert "takeown /F $dirPath" in content, "Missing takeown call in repair block"
    assert "icacls $dirPath /setowner $trueUser" in content, "Missing icacls /setowner call"
    print("[PASS] heal-appdata-acl action and sandbox ACE guard properly defined.")
    
    # 4. Outdated scope detection and table parser
    assert "HKCU:\\Software\\Microsoft\\Windows\\CurrentVersion\\Uninstall" in content, "Missing HKCU Uninstall registry query"
    assert "$userScopeNames" in content, "Missing $userScopeNames collection"
    assert "$idxId" in content and "$idxVersion" in content and "$idxAvail" in content and "$idxSource" in content, "Missing header-index column parser variables"
    print("[PASS] Outdated action uses registry queries and dynamic header-index table parsing.")
    
    # 5. systemRepairMenu Option 13
    assert "[13]" in content, "Missing Option [13] in menu"
    assert ":healAppDataAcl" in content, "Missing :healAppDataAcl subroutine"
    assert 'if "!choice!"=="13" goto :healAppDataAcl' in content, "Missing choice 13 routing"
    print("[PASS] Option [13] and :healAppDataAcl subroutine wired in :systemRepairMenu.")
    
    # 6. Self-healing guards in performUpdates and startInstallation
    pos_install = content.find("\n:startInstallation")
    pos_listoutdated = content.find("\n:listOutdated", pos_install)
    install_section = content[pos_install:pos_listoutdated]
    assert "heal-appdata-acl" in install_section, "startInstallation missing heal-appdata-acl guard"
    
    pos_perform = content.find("\n:performUpdates")
    pos_maint = content.find("\n:maintenanceMenu", pos_perform)
    update_section = content[pos_perform:pos_maint]
    assert update_section.count("heal-appdata-acl") >= 2, "performUpdates missing per-package or loop-end heal-appdata-acl guard"
    print("[PASS] Self-healing guards present in :startInstallation and :performUpdates.")
    
    # 7. Interactive UAC mode does not swallow stdin (<nul)
    pos_uac = content.find('if "!isInteractiveUac!"=="1" (')
    pos_uac_end = content.find(') else (', pos_uac)
    uac_block = content[pos_uac:pos_uac_end]
    assert "<nul" not in uac_block.lower(), "Interactive UAC block should not redirect stdin from <nul"
    print("[PASS] Interactive UAC block does not swallow stdin with <nul.")

    # 8. Safe log file cleanup: del /f /q AND rmdir /s /q
    for log_name in ["winget_spec.log", "winget_install.log", "winget_uninstall.log"]:
        assert 'del /f /q "%temp%\\' + log_name + '"' in content, "Missing del /f /q for " + log_name
        assert 'rmdir /s /q "%temp%\\' + log_name + '"' in content, "Missing rmdir /s /q for " + log_name
    print("[PASS] Temporary installer logs are safely purged with del /f /q AND rmdir /s /q.")

    # 9. Directory check on type operations
    type_checks = [
        ('if exist "%temp%\\winget_spec.log" if not exist "%temp%\\winget_spec.log\\*"', 'winget_spec.log'),
        ('if exist "%temp%\\winget_install.log" if not exist "%temp%\\winget_install.log\\*"', 'winget_install.log'),
        ('if exist "%temp%\\winget_uninstall.log" if not exist "%temp%\\winget_uninstall.log\\*"', 'winget_uninstall.log'),
        ('if exist "%temp%\\safety_scanner_install.log" if not exist "%temp%\\safety_scanner_install.log\\*"', 'safety_scanner_install.log')
    ]
    for pattern, name in type_checks:
        assert pattern in content, "Missing directory check before typing " + name
    print("[PASS] All log type operations verify the target is a file (not a directory) and silence stderr.")

    # 10. Background tasks in :performUpdates run detached without /b and isolate stdin
    assert 'start "" powershell -WindowStyle Hidden' in update_section, "performUpdates background PowerShell should use detached WindowStyle Hidden"
    assert '/b powershell' not in update_section, "performUpdates background tasks must not use /b console sharing"
    print("[PASS] Background update triggers run detached without console sharing.")

    # 11. No log dumping on success
    pos_succ = update_section.find('set "result[%%k]=SUCCESS"')
    pos_succ_end = update_section.find('echo  %GREEN%Update for', pos_succ)
    succ_block = update_section[pos_succ:pos_succ_end]
    assert "type " not in succ_block, "Success branch should not dump verbose log"
    print("[PASS] Successful software updates do not dump verbose installer logs.")

    # 12. ReBAR and HDR Status detection in sysinfo
    pos_sysinfo = content.find("if ($action -eq 'sysinfo') {")
    pos_sysinfo_end = content.find("elseif ($action -eq 'search') {", pos_sysinfo)
    sysinfo_block = content[pos_sysinfo:pos_sysinfo_end]
    assert "MonitorDataStore" in sysinfo_block, "sysinfo missing MonitorDataStore HDR query"
    assert "HDREnabled" in sysinfo_block, "sysinfo missing HDREnabled check"
    assert "BAR1 Memory Usage" in sysinfo_block, "sysinfo missing nvidia-smi BAR1 check"
    assert "KMD_EnableResizableBAR" in sysinfo_block, "sysinfo missing AMD KMD_EnableResizableBAR check"
    assert "Win32_DeviceMemoryAddress" in sysinfo_block, "sysinfo missing Above-4G PCIe memory resource check"
    assert "Write-Output ('ReBARStatus=' + $rebarStatus)" in sysinfo_block, "sysinfo missing ReBARStatus output"
    assert "Write-Output ('HDRStatus=' + $hdrStatus)" in sysinfo_block, "sysinfo missing HDRStatus output"
    print("[PASS] Universal ReBAR and HDR multi-vendor detection implemented in PS_SCRIPT.")

    # 13. Fallback variable defaults in batch
    assert 'if not defined ReBARStatus set "ReBARStatus=Unknown"' in content, "Missing ReBARStatus fallback default"
    assert 'if not defined HDRStatus set "HDRStatus=Unknown"' in content, "Missing HDRStatus fallback default"
    print("[PASS] Fallback defaults for ReBARStatus and HDRStatus defined.")

    # 14. Main menu display line
    assert "Graphics Features :%RESET% %WHITE%ReBAR: !ReBARStatus! ^| HDR: !HDRStatus!%RESET%" in content, "Missing Graphics Features line in mainMenu"
    print("[PASS] Main menu correctly formatted with Graphics Features (ReBAR & HDR).")

    print("\nALL V5.7 VERIFICATION CHECKS PASSED!")

if __name__ == "__main__":
    test_v57_enhancements()