# WinSysCLI - Windows Package Updater and System Maintenance Tool

A single-file, interactive Windows Terminal utility ([winsyscli.bat](winsyscli.bat)) built around `winget` (Windows Package Manager), Microsoft Store CLI, and native Windows diagnostics. It combines a real-time hardware and OS dashboard with safety-first software updates, package discovery, and supporting system maintenance tools.

---

## Key Features

### 1. Safe Software Updates via Winget (Core Feature)
Keep installed applications up to date without breaking self-updating software or user-scoped installations:
* **Smart Update Scanning and Batch Execution:** Lists available updates with aligned version comparisons (`Current Ver -> New Ver`) and lets you update individual packages, ranges (`1, 3, 5-7`), or all eligible apps (`A`).
* **Auto-Exclusion of Self-Updating Software:** Automatically excludes known self-updating game launchers and runtimes (such as Steam, Battle.net, Epic Games, Discord, EA App, Ubisoft Connect, GOG Galaxy, Riot Games, WSL, and OpenAL) so Winget never conflicts with their built-in updaters.
* **Custom Package Pinning (`p:Number` and `[P]`):** Pin any application directly from the update list or manage, add, and remove blocking Winget pins (`winget pin`) in the Pin Manager.
* **Unknown-Version Filtering (`[K]`):** Hides packages with missing registry version strings by default to avoid unnecessary reinstall loops (toggleable on demand).
* **User-Scope and UAC Guardrails:** Clearly labels `[User Scope]` and `[Requires UAC]` packages, hides user-scoped apps in Administrator mode by default (`[U]` to toggle), automatically queues `Windows Terminal` last so active sessions are not interrupted mid-batch, retries dual-scope MSI upgrades (`ALLUSERS=1`), and offers one-key pinning if an installer fails.
* **Download Speed Optimizer (`[D]`):** Switch Winget between `WinINet [Fast]` (direct HTTP) and `Standard [Slow]` (Delivery Optimization).
* **On-Demand Microsoft Store Updates (`[S]`):** Query and selectively update Microsoft Store apps via the Store CLI.

### 2. Real-Time System Information Dashboard
On launch, WinSysCLI gathers and displays a live overview of your machine:
* **Status and Metadata:** Host name, active interactive user, Administrator status, live internet connectivity, active network IP/adapter, and Winget download mode.
* **Operating System and Hardware:** Windows edition/build (with `[Reboot Pending]` indicator), CPU model and core/thread count, RAM capacity/type/manufacturer/part number with decoded factory-rated speed vs. active running speed (`[OC]` detection), GPU model/VRAM with Resizable BAR (`ReBAR`) status, GPU driver version/date, motherboard and BIOS version, system drive free space, and display resolution/refresh rate with `HDR` and `Mouse Accel` status.

### 3. Installed Software Inventory and New Software Search
* **Installed Software Inventory (`[1]`):** Browse installed applications with exact Winget/Store Package IDs, filter out noisy Windows system runtimes (`[F]`), copy Package IDs to the clipboard (`c:Number`), uninstall apps (`u:Number`), or open a searchable PowerShell `Out-GridView` window (`[G]`).
* **Search and Install New Software (`[3]`):** Search Winget by Name, ID, or Publisher (`pub:`), filter with wildcards (`*`, `?`), sort alphabetically (`[N]`) or by release date (`[D]`), inspect package details (`s:Number`), and queue multiple installs (`i:1,2`).

### 4. Supporting Maintenance and System Repair Tools
* **System Maintenance and Log Tools (`[4]`):** View or purge the activity log (`%COMPUTERNAME%_update_log.txt`), configure Winget download speed, export or import your installed software list (`winget export` / `winget import`), and open Windows Update in Windows Settings.
* **System Integrity and Repair Tools (`[5]`):** Supporting 13-in-1 diagnostics and repair menu (SFC, DISM, CHKDSK, Network Reset, System Restore Point, Windows Update Cache Reset, AppData ACL repair, and more) with command previews and `[Y/N]` confirmation before execution.

---

## How to Run

1. **Download:** Save [winsyscli.bat](winsyscli.bat) to your Windows PC.
2. **Launch:** Double-click `winsyscli.bat` (or run it from Windows Terminal).
   * Running as a **standard user** is recommended for everyday Winget updates to protect user-scoped apps.
   * Press **`[E]`** in the Main Menu whenever you want to relaunch elevated via UAC for system-wide repairs.
3. **Interact:** Follow the numbered menus and prompts (`[ENTER]` or `[0]` to navigate back).

---

## Project Structure and Verification

* **Version:** `6.2`
* **Main Script:** [winsyscli.bat](winsyscli.bat)
* **Tests and Helpers:** [dev/](dev/)
  ```powershell
  python dev/tests/test_labels.py
  python dev/tests/test_v62.py
  ```
