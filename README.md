# WinSysCLI - Windows Package Updater and System Maintenance Tool

A single-file, interactive Windows Terminal utility ([winsyscli.bat](winsyscli.bat)) built around `winget` (Windows Package Manager) and native Windows tools. It pairs a live hardware and OS dashboard with safe, hassle-free software updates, package discovery, and supporting maintenance utilities.

![WinSysCLI Main Menu](assets/main-menu.jpg)

---

## Key Features

### Safe Software Updates (Core Feature)
* **Winget Update Management:** Scans installed software and updates packages individually, in groups, or all at once.
* **Built-In Upgrade Safety:** Automatically excludes self-updating apps (such as game launchers and runtimes) so Winget does not break their internal updaters, and hides packages with unknown versions by default.
* **Custom Pinning:** Pin any application you want to keep out of the update list.
* **User-Scope Protection:** Protects per-user installations by running safely without elevation by default and clearly flagging packages that require UAC.
* **Optional Extras:** Includes on-demand Microsoft Store CLI updates and a one-click Winget download speed optimizer (`WinINet`).

![WinSysCLI Available Software Updates](assets/software-updates.jpg)

### Live System Information Dashboard
Most Windows users have to dig through Settings, BIOS menus, or install third-party utilities just to see their exact hardware specs. On startup, WinSysCLI immediately gives you a clear, at-a-glance breakdown:
* **CPU Specifications:** Full processor model name along with physical core and logical thread counts.
* **Motherboard and BIOS:** Exact motherboard vendor, model name, and current BIOS version (helpful before updating firmware or checking compatibility).
* **Memory (RAM) Details:** Total capacity, DDR generation, manufacturer, and exact module part number—plus decoded **factory-rated speed** vs. **actual running speed** (automatically flagging active XMP/overclocking with `[OC]`).
* **Graphics, Storage, and Display:** GPU model and VRAM, Resizable BAR (`ReBAR`) status, graphics driver version/date, system drive free space, and display resolution/refresh rate with `HDR` and `Mouse Accel` status.
* **System and Network Status:** Windows edition and build (with `[Reboot Pending]` alerts), host name, active user, Administrator state, internet status, IP address, and Winget download mode.

### Software Inventory and Search
* **Installed Software:** Browse installed apps with their real Package IDs, filter out Windows system runtimes, copy IDs, uninstall apps, or open an interactive grid view.
* **Search and Install:** Search Winget by name, ID, or publisher, sort results by name or release date, and install one or more packages directly.

### Supporting Maintenance, Network, and Repair Tools
* **Windows Update and Logs/Export:** Launch Windows Update directly from the Main Menu, view or purge the activity log, and export or import your installed software list.
* **Network Telemetry and IPv4/IPv6 Priority:** Inspect active adapter/driver/MAC, gateway router, public IP and location (city, region, country), upstream DNS/ISP, and connectivity status, or prioritize IPv4 over IPv6 (`::ffff:0:0/96`) to fix throttled IPv6 download speeds without a reboot.
* **System Repair Utilities:** Guided Windows repair tools (SFC, DISM, CHKDSK, Winsock/TCP-IP reset, and more) with command previews before execution.

---

## Download and Run (No Git Required)

WinSysCLI is a **single portable `.bat` file**—no installer or Git setup is needed, and it works out of the box on a standard Windows 10 or Windows 11 PC.

### Option 1: Download from Your Browser (Easiest)
1. Open [winsyscli.bat](https://github.com/grindrunner/WinSysCLI/blob/main/winsyscli.bat) on GitHub.
2. Click the **Download raw file** button (the download arrow icon in the top-right corner of the file viewer) and save it to a folder such as `Downloads` or `C:\Tools\WinSysCLI\`.
3. Double-click `winsyscli.bat` to run it.
   * *If Windows SmartScreen shows **"Windows protected your PC"**, click **More info** and then **Run anyway** (this is normal for newly downloaded `.bat` scripts).*

### Option 2: One-Line PowerShell Download
Open **PowerShell** or **Windows Terminal** and run:
```powershell
Invoke-WebRequest -UseBasicParsing -Uri "https://raw.githubusercontent.com/grindrunner/WinSysCLI/main/winsyscli.bat" -OutFile "$env:USERPROFILE\Downloads\winsyscli.bat"; if ($?) { & "$env:USERPROFILE\Downloads\winsyscli.bat" }
```

### Option 3: Clone with Git (For Developers)
Git is **not** preinstalled on a standard Windows PC. If you don't have Git yet, install it first with Winget (then open a new terminal window):
```powershell
winget install --id Git.Git -e --source winget
```
Then clone and run:
```powershell
git clone https://github.com/grindrunner/WinSysCLI.git
cd WinSysCLI
.\winsyscli.bat
```

### Tips
* **Standard User vs. Administrator:** Running normally (without Administrator) is recommended for everyday Winget updates to protect user-scoped apps. Press **`[E]`** inside the Main Menu whenever you need Administrator rights for system repairs.
* **Activity Log:** WinSysCLI saves a local log (`%COMPUTERNAME%_update_log.txt`) in the same folder as `winsyscli.bat`.
* **Winget:** Included on modern Windows 10/11 PCs; if missing on a fresh install, WinSysCLI detects it and helps install it.

---

## Project Info

* **Version:** `6.4.1`
* **Script:** [winsyscli.bat](winsyscli.bat)
* **Tests and Helpers:** [dev/](dev/) (`python dev/tests/test_labels.py` and `python dev/tests/test_v64.py`)
