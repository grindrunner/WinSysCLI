# WinSysCLI - Windows Package Updater and System Maintenance Tool

A powerful, interactive command-line tool ([winsyscli.bat](winsyscli.bat)) for Windows systems. It serves as a unified console wrapper around `winget` (Windows Package Manager), Microsoft Store CLI, and native Windows diagnostics utilities to automate updates, gather system details, and execute system repair workflows.

---

## Current Version and State

* **Script Version:** 6.2
* **Main Script File:** [winsyscli.bat](winsyscli.bat)
* **Log File:** `%COMPUTERNAME%_update_log.txt` (written automatically in the script's directory)
* **Development Directory:** [dev/](dev/) (contains the test suite and temporary helper files)

---

## Key Features

### 1. Real-Time System Specifications and Status
When launched, the script dynamically gathers and displays:
* **Elevated Status:** Detects if running with Administrator rights.
* **Network Status:** Live internet connectivity check and IP address.
* **System Specs:** OS build details, CPU cores and threads, rated and running RAM speed, GPU info and driver version, motherboard details, BIOS version, free disk space on the system drive, active display resolution, and graphics features (Resizable BAR and HDR status).

### 2. Software Inventory Management
* **Standard Inventory List:** Query all installed packages via `winget`.
* **Interactive Grid Window:** Launches a separate, lightweight PowerShell grid window based on registry data for sorting, filtering, and searching installed software.

### 3. Outdated Package Scanning and Updates
* **Rapid Non-Blocking Winget Scan**: The automatic update check relies purely and rapidly on `winget` with streamlined 2-step progress (`[1/2] Updating Winget sources...` and `[2/2] Querying Winget package updates...`), removing background Store service query delays.
* **Dedicated On-Demand Microsoft Store Management (`[S]`)**: In the software update menu, pressing `[S]` triggers a dedicated scan via the Microsoft Store CLI (`store updates`), presenting pending Store apps with Publisher, New Version, and Release Date, and enabling selective or batch installations on-demand.
* Integrates MDM sync and Windows Update automatic app update triggers to ensure Microsoft Store updates are pulled down.
* Displays a detailed list of outdated packages and allows individual or bulk installation.

### 4. Advanced Software Search and Installation
* Allows searching by Name, ID, or Publisher (using the `pub:` prefix).
* Supports wildcards (`*` for zero or more characters, `?` for a single character) with case-insensitive post-filtering.
* Offers sorting by application name (A-Z) or release date (using a parallelized, multi-threaded PowerShell RunspacePool).
* Supports queueing and installing multiple packages in a single command (e.g., `i:1,2,3`).

### 5. System Maintenance and Diagnostics (13-in-1 Tools)
Provides an interactive menu for crucial repair tasks:
1. **Create System Restore Point:** Back up system settings and registry.
2. **Launch Windows Disk Cleanup Utility:** Run cleanmgr to free disk space.
3. **Clean up Windows Component Store (WinSxS):** Prune outdated update backups.
4. **Access Network and Connectivity Repairs Menu:** Resolve network dropouts.
5. **Run System File Checker (SFC) Scan:** Repair corrupted files using local images.
6. **Run Deployment Image Servicing (DISM) Repair:** Verify local repair source health.
7. **Reset Microsoft Store Cache (WSReset):** Reset the Store database.
8. **Rebuild Windows Search Indexing:** Reset search index for missing results.
9. **Run Sequential Multi-Stage System Repair:** Sequence of DISM, SFC, and WSReset (with confirmation guardrail).
10. **Perform Storage Drive Integrity Scan (chkdsk):** Online disk check without requiring a reboot.
11. **Reset Windows Update Agent and Cache:** Rebuild local update database.
12. **Run Microsoft Safety Scanner:** Interactive antivirus and malware scanning, automatically downloading the latest scanner if missing.
13. **Repair User AppData Permissions and Sandbox ACLs:** Restores active user ownership and Chromium/Electron AppContainer sandbox permissions (`ALL APPLICATION PACKAGES` / `*S-1-15-2-1`) on `%LOCALAPPDATA%` and per-user application folders to fix broken applications (such as Discord, Gemini Desktop, or VS Code) after elevated maintenance, while protecting Antigravity directories.

---

## How to Run

1. **Download:** Place [winsyscli.bat](winsyscli.bat) on your Windows machine.
2. **Run as Administrator:** Right-click the batch file and select **Run as Administrator** (essential for system repairs and software installations).
3. **Interact:** Follow the numbered menus and prompts.

---

## Development and Verification

To keep the workspace clean, all verification and helper files are located in the `dev/` directory:
* Run the label validation tests:
  ```bash
  python dev/tests/test_labels.py
  ```
