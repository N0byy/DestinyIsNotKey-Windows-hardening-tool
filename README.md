# Windows Hardening Script

An interactive Windows hardening script (`batch` + `PowerShell`) that detects system and hardware state, applies configurable security and privacy policies, logs verification results, and supports choice-aware rollback.

## Requirements

- **OS:** Windows 10 (build `19041` / 2004 or newer) or later (includes checks/notes for Home, Pro/Enterprise, Server, and domain-joined systems)
- **Privileges:** Administrator (the script attempts self-elevation via UAC if not already elevated)
- **Tools:** `powershell.exe` (required) along with standard Windows utilities (`reg.exe`, `sc.exe`, `auditpol.exe`, `wevtutil.exe`, `bcdedit.exe`, `powercfg.exe`, `netsh.exe`, `schtasks.exe`, `icacls.exe`, `gpresult.exe`)

## Warning & Safety Notes

> **Create a Windows System Restore point before running this script.** This script modifies registry keys, services, boot configuration, optional features/capabilities, and system policies. Depending on your selections, some changes can disrupt legacy devices, remote management, printers, VPNs, virtual machines, anti-cheat, or user workflows.

- **UEFI-locked Credential Guard:** Enabling UEFI-locked Credential Guard (`LsaCfgFlags=1`) cannot simply be toggled off later without clearing the UEFI variable.
- **Removed features & capabilities:** Optional Windows features and capabilities removed during hardening are not automatically restored by registry/service rollback alone.
- **Provided "AS IS":** Use at your own risk and test in a non-production or VM environment first.

## Quick Start

1. Download or clone the repository.
2. Right-click the `.bat` script and choose **Run as administrator** (or run it from an elevated prompt).
3. Choose a run mode when prompted (press **Enter** to accept the default).

## Run Modes

| Mode | Behavior |
| :--- | :--- |
| **`I` (Interactive)** | Prompts through sections with defaults shown (`Enter` accepts default). *(Default)* |
| **`A` (Auto)** | Applies default choices automatically without interactive prompts. |
| **`D` (Dry-Run)** | Previews actions without modifying registry keys, services, boot entries, or logs. |
| **`R` (Revert)** | Restores backed-up `.reg` files, applies choice-aware resets from `choices.txt`, and refreshes Group Policy. |
| **`L` (List)** | Displays a full summary of hardening areas and lets you switch directly into Auto mode. |

## What It Covers

- **Preflight & Backup:** Checks write permissions, missing tools, pending reboots, prior rollback folders, OS build/edition, domain status, hardware/app presence (Bluetooth, camera, microphone, OneDrive), and firmware state (Secure Boot, TPM). Exports `.reg` backups, attempts a System Restore checkpoint, and writes `hardening-<timestamp>.log` and `gpresult.html`.
- **01 — TLS / SChannel:** Minimum DH/RSA key lengths (2048-bit), weak cipher/hash/protocol hardening, renegotiation/SCSV controls, `.NET` strong crypto/TLS defaults, and DTLS 1.2 / TLS 1.3 enablement where supported.
- **02 — SMB / NetBIOS / Legacy Network:** Optional SMBv1 removal, admin share/null session hardening, `LmCompatibilityLevel`, anonymous access restrictions, NetBIOS disabling, and SMB signing/compression/guest controls.
- **03 — DNS / Name Resolution:** DoH mode (`Required`, `Opportunistic`, or `Skip`), LLMNR/mDNS/WPAD disabling, IPv6 privacy extensions, and optional IPv6 transition tunnel disabling.
- **04 — Kernel / Mitigations / Virtualization Security:** Optional VBS/Credential Guard, crash dump mode, Kernel Shadow Stack, boot flags (`testsigning`, `debug`, `nx`), Exploit Protection system mitigations, driver blocklist, and pagefile clearing at shutdown.
- **05 — Accounts / Logon / UAC / Credentials:** `NoLMHash`, `WDigest` off, `RunAsPPL`, NTLM auditing/restrictions, Guest account disable, UAC/credential policies, optional password/lockout & idle lock (non-domain), optional built-in `Administrator` disable, and autologon credential cleanup.
- **06 — Remote Access:** Optional disabling/hardening of Remote Desktop, Remote Assistance, WinRM, Remote Registry, WebClient, and RPC settings.
- **07 — Devices / Printing / Removable Media:** Optional Print Spooler disable, Fax disable, optional hibernation disable, removable media executable blocking, and Kernel DMA Protection enumeration policy.
- **08 — Wireless / Media / Gaming:** Conditional Bluetooth service option, optional Xbox/UPnP/SSDP/WMP service disabling, and simultaneous connection restriction option.
- **09 — Scripting / Office / Legacy Features:** Optional Windows Script Host disable, `.hta` restriction, internet Office macro blocking (All or Core apps), and removal of PowerShell v2 and legacy optional features/capabilities.
- **10 & 10b — Privacy / Telemetry / AI / Feature Toggles:** Telemetry, feedback, consumer/Spotlight/Cortana/Feeds/Copilot/Recall/Game DVR/Nearby Sharing/Phone Link toggles, scheduled task disables, and optional `SysMain`/`WSearch` or Recent/Jump-List cleanup.
- **11 — App Privacy Permissions:** Conditional/optional background app and permission policies, OneDrive sync policy, and microphone/camera access toggles.
- **12 — Audit / Logging:** Command-line auditing, audit subcategories, Security/System event log sizes, PowerShell ScriptBlock logging & transcription to a locked folder, `RemoteSigned` execution policy, and optional PSReadLine history cleanup.
- **13 — Domain-Only Hardening:** Optional Kerberos AES-only, LDAP signing/channel binding, and `CachedLogonsCount=1` on domain-joined machines.
- **14 — Explorer / Misc:** Installer/attachment/MOTW/Edge PDF/Autorun/Autoplay/Explorer settings and Windows Update driver exclusion (`ExcludeWUDriversInQualityUpdate`).
- **15 & 16 — Verification & Finish:** Reads back key registry values, logs pass/fail counts, runs `gpupdate /force` and `gpresult /h`, saves `choices.txt`, and offers a reboot.

## Rollback & Logs

Each non-dry-run execution creates a timestamped rollback folder (`rollback-<timestamp>`) and log file (`hardening-<timestamp>.log`) in the script directory (or `%TEMP%` if the script folder is not writable). To revert changes, run the script and select mode **`R`**.

## License

MIT License. See the license header in the script (Copyright (c) 2026 noby aka derealization).

