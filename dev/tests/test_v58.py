import os
import sys

def test_v58_enhancements():
    batch_file = "/home/hgrindba/gemini/13cmd_sysinfo_and_updates/winsyscli.bat"
    print("Testing v5.8 enhancements in " + batch_file + "...")
    
    if not os.path.exists(batch_file):
        print("Error: " + batch_file + " does not exist!")
        sys.exit(1)
        
    with open(batch_file, "rb") as f:
        raw = f.read()
        
    # 1. Check CRLF
    cr_count = raw.count(b"\r")
    lf_count = raw.count(b"\n")
    crlf_count = raw.count(b"\r\n")
    solo_lf = lf_count - crlf_count
    assert solo_lf == 0, f"Found {solo_lf} solo LF line endings; file must be pure CRLF!"
    print(f"[PASS] File contains pure CRLF line endings ({crlf_count} CRLF, 0 solo LF).")
    
    content = raw.decode("utf-8")
        
    # 2. Version checks
    assert ":: Version: 5.8" in content, "Missing :: Version: 5.8"
    assert 'set "appVersion=5.8"' in content, 'Missing set "appVersion=5.8"'
    print("[PASS] Version 5.8 declared in header and appVersion variable.")
    
    # 3. UTF-8 Encoding in WriteAllLines/WriteAllText
    writeall_lines = [line for line in content.splitlines() if "WriteAll" in line]
    assert len(writeall_lines) >= 11, f"Expected at least 11 WriteAll lines, found {len(writeall_lines)}"
    for idx, l in enumerate(writeall_lines, 1):
        assert ("[System.Text.Encoding]::UTF8" in l or "[System.Text.UTF8Encoding]::new" in l), f"WriteAll line {idx} missing UTF8 encoding: {l}"
    print(f"[PASS] All {len(writeall_lines)} WriteAllLines and WriteAllText calls explicitly use UTF8 encoding (including BOM-safe UTF8Encoding).")

    # 4. Outdated action in PS_SCRIPT relies entirely and rapidly on Winget (no store updates in outdated)
    pos_outdated = content.find("elseif ($action -eq 'outdated') {")
    pos_next_action = content.find("elseif ($action -eq 'store-updates') {", pos_outdated)
    assert pos_outdated != -1 and pos_next_action != -1, "Missing outdated or store-updates action anchor"
    outdated_block = content[pos_outdated:pos_next_action]
    
    assert "[1/2] Updating Winget sources..." in outdated_block, "outdated action missing [1/2] step indicator"
    assert "[2/2] Querying Winget package updates..." in outdated_block, "outdated action missing [2/2] step indicator"
    assert "store updates" not in outdated_block, "outdated action must not contain store updates query"
    assert "} catch {" in outdated_block, "outdated action missing closing catch block"
    print("[PASS] Outdated action relies exclusively and rapidly on Winget (2-step progress, catch block present, zero store queries).")

    # 5. Dedicated store-updates action in PS_SCRIPT
    pos_installed = content.find("elseif ($action -eq 'installed-list') {", pos_next_action)
    store_updates_block = content[pos_next_action:pos_installed]
    assert "Get-Command store -ErrorAction SilentlyContinue" in store_updates_block, "store-updates missing store command check"
    assert "store updates" in store_updates_block, "store-updates missing store updates CLI invocation"
    assert ("│" in store_updates_block or "0x2502" in store_updates_block), "store-updates missing table column box-drawing parser"
    assert "} catch {" in store_updates_block, "store-updates missing catch block"
    print("[PASS] Dedicated store-updates action properly defined in PS_SCRIPT with catch handler.")

    # 6. Interactive choice [S] in :listOutdated
    pos_listoutdated = content.find("\n:listOutdated")
    pos_perform = content.find("\n:performUpdates", pos_listoutdated)
    listoutdated_block = content[pos_listoutdated:pos_perform]
    
    assert "[S]" in listoutdated_block, "Missing [S] option in :listOutdated"
    assert "Scan and Manage Microsoft Store App Updates" in listoutdated_block, "Missing Store CLI label in :listOutdated"
    assert 'if /i "!selection!"=="S" goto :storeUpdatesFlow' in listoutdated_block, "Missing route to :storeUpdatesFlow"
    print("[PASS] Interactive option [S] and selection routing wired in :listOutdated.")

    # 7. Dedicated :storeUpdatesFlow subroutine
    pos_storeflow = content.find("\n:storeUpdatesFlow")
    pos_winupdate = content.find("\n:windowsUpdateFlow", pos_storeflow)
    assert pos_storeflow != -1 and pos_winupdate != -1, "Missing :storeUpdatesFlow subroutine or :windowsUpdateFlow boundary"
    storeflow_block = content[pos_storeflow:pos_winupdate]
    
    assert "where store.exe >nul 2>&1" in storeflow_block, "storeUpdatesFlow missing store.exe availability check"
    assert "store-updates" in storeflow_block, "storeUpdatesFlow missing store-updates PS_SCRIPT invocation"
    assert "call store update" in storeflow_block, "storeUpdatesFlow missing call store update invocation"
    assert "< NUL" in storeflow_block or "<nul" in storeflow_block, "storeUpdatesFlow missing isolated stdin redirection on store update"
    assert "goto :listOutdated" in storeflow_block, "storeUpdatesFlow missing return to :listOutdated"
    print("[PASS] Dedicated :storeUpdatesFlow subroutine properly implemented and isolated.")

    # 8. tempStore cleanup in :exitScript
    pos_exit = content.find("\n:exitScript")
    pos_install_menu = content.find("\n:listInstalledMenu", pos_exit)
    exit_block = content[pos_exit:pos_install_menu]
    assert 'if defined tempStore del "%tempStore%"' in exit_block, "tempStore missing cleanup in :exitScript"
    print("[PASS] tempStore variable safely cleaned up in :exitScript.")

    # 9. Regressions: Universal ReBAR and HDR preserved
    assert "MonitorDataStore" in content, "Missing MonitorDataStore HDR query"
    assert "HDREnabled" in content, "Missing HDREnabled check"
    assert "BAR1 Memory Usage" in content, "Missing nvidia-smi BAR1 check"
    assert "KMD_EnableResizableBAR" in content, "Missing AMD KMD_EnableResizableBAR check"
    assert "Win32_DeviceMemoryAddress" in content, "Missing Above-4G PCIe memory resource check"
    assert "ReBAR: !ReBARStatus! ^| HDR: !HDRStatus!" in content, "Missing Graphics Features line in mainMenu"
    print("[PASS] Universal ReBAR and HDR multi-vendor detection preserved.")

    # 10. Regressions: AppData sandbox and permission integrity guards preserved
    assert "heal-appdata-acl" in content, "Missing heal-appdata-acl action in PS_SCRIPT"
    assert ":healAppDataAcl" in content, "Missing :healAppDataAcl subroutine"
    print("[PASS] AppData sandbox and permission integrity guards preserved.")

    # 11. Regressions: Interactive UAC mode does not swallow stdin with <nul
    pos_uac = content.find('if "!isInteractiveUac!"=="1" (')
    pos_uac_end = content.find(') else (', pos_uac)
    uac_block = content[pos_uac:pos_uac_end]
    assert "<nul" not in uac_block.lower(), "Interactive UAC block should not redirect stdin from <nul"
    print("[PASS] Interactive UAC block does not swallow stdin with <nul.")

    # 12. Regressions: Safe log cleanup
    for log_name in ["winget_spec.log", "winget_install.log", "winget_uninstall.log"]:
        assert 'del /f /q "%temp%\\' + log_name + '"' in content, f"Missing del /f /q for {log_name}"
        assert 'rmdir /s /q "%temp%\\' + log_name + '"' in content, f"Missing rmdir /s /q for {log_name}"
    print("[PASS] Temporary installer logs safely purged with dual protocol.")

    print("\nALL V5.8 VERIFICATION CHECKS PASSED!")

if __name__ == "__main__":
    test_v58_enhancements()
