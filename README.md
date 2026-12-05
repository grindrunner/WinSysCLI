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

### Live System Information Dashboard
On startup, WinSysCLI displays a clean summary of your system:
* **Status:** Host name, active user, Administrator state, internet status, IP address, and Winget download mode.
* **Hardware and OS:** Windows edition/build (with pending reboot detection), CPU, RAM (with rated vs. overclocked speed detection), GPU/VRAM and ReBAR status, graphics driver, motherboard and BIOS, system disk space, and display resolution/HDR/mouse acceleration status.

### Software Inventory and Search
* **Installed Software:** Browse installed apps with their real Package IDs, filter out Windows system runtimes, copy IDs, uninstall apps, or open an interactive grid view.
* **Search and Install:** Search Winget by name, ID, or publisher, sort results by name or release date, and install one or more packages directly.

### Supporting Maintenance and Repair Tools
* View or clear the activity log, export/import your installed software list, open Windows Update, or run guided Windows repair utilities (SFC, DISM, CHKDSK, network reset, and more) with command previews before execution.

---

## Quick Start

1. Download [winsyscli.bat](winsyscli.bat) to your Windows PC.
2. Double-click `winsyscli.bat` (or run it in Windows Terminal).
   * Running as a **standard user** is recommended for everyday Winget updates.
   * Use the built-in UAC option whenever you want to elevate for system-wide repairs.

---

## Project Info

* **Version:** `6.2`
* **Script:** [winsyscli.bat](winsyscli.bat)
* **Tests and Helpers:** [dev/](dev/) (`python dev/tests/test_labels.py` and `python dev/tests/test_v62.py`)
