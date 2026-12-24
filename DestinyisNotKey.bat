@echo off
setlocal EnableExtensions DisableDelayedExpansion

rem ============================================================================
rem MIT License - Copyright (c) 2026 noby aka derealization
rem Permission is hereby granted, free of charge, to any person obtaining a copy
rem of this software and associated documentation files (the "Software"), to deal
rem in the Software without restriction, including without limitation the rights
rem to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
rem copies of the Software, and to permit persons to whom the Software is
rem furnished to do so, subject to the following conditions: The above copyright
rem notice and this permission notice shall be included in all copies or
rem substantial portions of the Software. THE SOFTWARE IS PROVIDED "AS IS",
rem WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED. IN NO EVENT SHALL THE
rem AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
rem LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
rem FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS
rem IN THE SOFTWARE.
rem
rem WARNING: Create a Windows System Restore point before running this script.
rem The author is NOT responsible or liable for any damage, data loss, service
rem disruption, configuration errors, or harm to devices resulting from running
rem or modifying this script.
rem
rem RECOVERY / ROLLBACK NOTE:
rem - Exported .reg files and choices.txt are saved in rollback-<timestamp>.
rem - Run this script and choose Mode R = Revert to undo changes based on
rem   recorded choices and backed-up .reg files.
rem - To re-enable a disabled service: sc.exe config <ServiceName> start= demand
rem - You can also restore from the System Restore checkpoint created before run.
rem ============================================================================
rem
rem STRUCTURE
rem   PREFLIGHT  tools, write access, pending reboot, prior rollback, detection
rem   MODE       Interactive (I), Auto (A), Dry-Run (D), Revert (R), or List (L)
rem   01 TLS / SCHANNEL            08 WIRELESS / MEDIA / GAMING
rem   02 SMB / NETBIOS / LEGACY   09 SCRIPTING / OFFICE / LEGACY
rem   03 DNS / NAME RESOLUTION    10 PRIVACY / TELEMETRY / AI / FOOTPRINT
rem   04 KERNEL / VBS / BOOT      10b FEATURE TOGGLES
rem   05 ACCOUNTS / LOGON / UAC   11 APP PRIVACY PERMISSIONS
rem   06 REMOTE ACCESS            12 AUDIT / LOGGING
rem   07 DEVICES / PRINTING / USB 13 DOMAIN-ONLY HARDENING
rem                               14 EXPLORER / MISC + WU DRIVER EXCLUSION
rem                               15 VERIFICATION + gpresult
rem                               16 FINISH / REBOOT
rem                               REVERT choice-aware rollback
rem
rem PRESS ENTER TO ACCEPT THE DEFAULT ON ANY PROMPT.
rem TIER 3 ITEMS (no functional cost) ARE APPLIED SILENTLY.
rem ============================================================================

echo ============================================================================
echo WARNING: Create a System Restore point before continuing.
echo This script modifies registry keys, services, and system policies.
echo Harm to devices, data loss, or errors are NOT the author's fault.
echo License: MIT (Copyright 2026 noby aka derealization)
echo ============================================================================
echo.

where powershell.exe >nul 2>&1 || (echo PowerShell is required. & pause & exit /b 1)

set "CONSOLEUSER=%USERNAME%"
if /i "%~1"=="--elevated" set "CONSOLEUSER=%~2"
if not defined CONSOLEUSER set "CONSOLEUSER=%USERNAME%"

fltmc >nul 2>&1
if errorlevel 1 (
    powershell.exe -NoProfile -Command "Start-Process -FilePath '%~f0' -ArgumentList '--elevated','%USERNAME%' -Verb RunAs" >nul 2>&1
    if errorlevel 1 (echo Run as administrator. & pause & exit /b 1)
    exit /b 0
)

for /f %%E in ('echo prompt $E ^| cmd') do set "ESC=%%E"
set "RED=%ESC%[91m"
set "RST=%ESC%[0m"

cls
echo %RED%============================================================%RST%
echo %RED% _   _ _____________   __%RST%
echo %RED%^| \ ^| ^|  _  ^| ___ \ \ / /%RST%
echo %RED%^|  \^| ^| ^| ^| ^|_/ /\ V / %RST%
echo %RED%^| . ` ^| ^| ^| ^| ___ \ \ /  %RST%
echo %RED%^| ^|\  \ \_/ / ^|_/ / ^| ^|  %RST%
echo %RED%\_^| \_/\___/\____/  \_/  %RST%
echo.
echo                  Windows Hardening Script
echo            %RED%Made By Derealization AKA Noby%RST%
echo %RED%============================================================%RST%
echo.

rem ---------------------------------------------------------------------------
rem PREFLIGHT
rem ---------------------------------------------------------------------------
set "BASE=%~dp0"
set "WTEST=%BASE%_wtest.tmp"
echo.>"%WTEST%" 2>nul
if not exist "%WTEST%" (
    set "BASE=%TEMP%\"
    set "WTEST=%BASE%_wtest.tmp"
    echo.>"%WTEST%" 2>nul
    set "BASE_FALLBACK=1"
)
if exist "%WTEST%" del "%WTEST%" >nul 2>&1

for /f %%I in ('powershell.exe -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%I"
if not defined STAMP set "STAMP=manual"
set "LOGFILE=%BASE%hardening-%STAMP%.log"
set "BK=%BASE%rollback-%STAMP%"
set /a FAILS=0
set /a VFAILS=0

echo [PREFLIGHT]
if defined BASE_FALLBACK (
    echo  WARNING: script folder not writable - log/rollback go to %TEMP%
)
for %%T in (reg.exe sc.exe auditpol.exe wevtutil.exe bcdedit.exe powercfg.exe netsh.exe schtasks.exe icacls.exe powershell.exe gpresult.exe) do (
    where %%T >nul 2>&1
    if errorlevel 1 echo  WARNING: missing tool %%T - sections that need it may fail
)

set "PENDING=0"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending" >nul 2>&1
if not errorlevel 1 set "PENDING=1"
reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager" /v PendingFileRenameOperations >nul 2>&1
if not errorlevel 1 set "PENDING=1"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired" >nul 2>&1
if not errorlevel 1 set "PENDING=1"
if "%PENDING%"=="1" (
    echo  WARNING: a reboot is pending - some settings may not apply until after reboot
)

set "PRIOR=0"
for /d %%D in ("%BASE%rollback-*") do set "PRIOR=1"
if "%PRIOR%"=="1" (
    echo  WARNING: an earlier rollback folder exists - this run backs up the CURRENT
    echo           state, which may already be hardened
)

set "BUILD=0"
for /f "tokens=3" %%B in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v CurrentBuildNumber 2^>nul ^| findstr /i "CurrentBuildNumber"') do set "BUILD=%%B"
if "%BUILD%"=="0" for /f "tokens=4-6 delims=[]. " %%a in ('ver') do set "BUILD=%%c"
set "BUILD_NUM=0"
for /f "delims=0123456789" %%Z in ("%BUILD%") do set "BUILD_NONNUM=%%Z"
if not defined BUILD_NONNUM if defined BUILD set "BUILD_NUM=%BUILD%"
set "BUILD_NONNUM="

set "EDITION=unknown"
for /f "tokens=3" %%E in ('reg query "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion" /v EditionID 2^>nul ^| findstr /i "EditionID"') do set "EDITION=%%E"
set "EDFAM=%EDITION:~0,4%"

set "DOMAINED=0"
set "HAS_BT=0"
set "HAS_CAM=0"
set "HAS_MIC=0"
for /f "tokens=1-4 delims=;" %%A in ('powershell.exe -NoProfile -Command "$dom=if((Get-CimInstance Win32_ComputerSystem).PartOfDomain){1}else{0};$bt=0;$cam=0;$mic=0;if(Get-PnpDevice -Class Bluetooth -EA SilentlyContinue){$bt=1};if(Get-PnpDevice -Class Camera,Image -EA SilentlyContinue){$cam=1};if(@(Get-ChildItem 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\MMDevices\Audio\Capture' -EA SilentlyContinue).Count -gt 0){$mic=1};'{0};{1};{2};{3}' -f $dom,$bt,$cam,$mic" 2^>nul') do (
    set "DOMAINED=%%A"
    set "HAS_BT=%%B"
    set "HAS_CAM=%%C"
    set "HAS_MIC=%%D"
)

set "HAS_OD=0"
if exist "%SystemRoot%\System32\OneDriveSetup.exe" set "HAS_OD=1"
if exist "%ProgramFiles%\Microsoft OneDrive\OneDrive.exe" set "HAS_OD=1"
reg query "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\OneDrive.exe" >nul 2>&1
if not errorlevel 1 set "HAS_OD=1"

set "SB_STATE=unknown"
set "TPM_STATE=unknown"
for /f "tokens=1-2 delims=;" %%A in ('powershell.exe -NoProfile -Command "$sb='unsupported';try{$sb=(Confirm-SecureBootUEFI -EA Stop)}catch{};$tpm='none';try{$t=Get-Tpm -EA Stop;if($t){$tpm=('Present='+$t.TpmPresent+',Ready='+$t.TpmReady)}}catch{};'{0};{1}' -f $sb,$tpm" 2^>nul') do (
    set "SB_STATE=%%A"
    set "TPM_STATE=%%B"
)

echo Detected: build %BUILD%, edition %EDITION%, domain-joined %DOMAINED%, console user %CONSOLEUSER%
echo Devices  : Bluetooth=%HAS_BT%  Camera=%HAS_CAM%  Microphone=%HAS_MIC%  OneDrive=%HAS_OD%
echo Firmware : SecureBoot=%SB_STATE%  TPM=%TPM_STATE%

if %BUILD_NUM% LSS 19041 (
    echo UNSUPPORTED: Windows 10 2004 ^(build 19041^) or newer is required.
    pause
    exit /b 2
)
if /i "%EDFAM%"=="Core" (
    echo WARNING: Windows Home detected - telemetry policy and some features are limited/clamped.
)
if /i "%EDFAM%"=="Serv" (
    echo WARNING: Windows Server detected - desktop/consumer keys are largely ignored.
)

rem ---------------------------------------------------------------------------
rem RUN MODE SELECTION (Interactive / Auto / Dry-Run / Revert / List)
rem ---------------------------------------------------------------------------
:mode_menu
echo.
echo [MODE]
echo   I = Interactive ^(go through prompts as usual^)
echo   A = Auto ^(no questions - apply defaults automatically^)
echo   D = Dry-Run ^(preview changes without modifying system state^)
echo   R = Revert ^(undo changes using recorded choices and backed-up .reg files^)
echo   L = List ^(view full list of changes before deciding to run Auto^)
set "RUN_MODE="
set /p "RUN_MODE=  Select mode [I/A/D/R/L] (Enter=I): "
if not defined RUN_MODE set "RUN_MODE=I"
set "_rm=%RUN_MODE:~0,1%"
set "RUN_MODE=I"
if /i "%_rm%"=="A" set "RUN_MODE=A"
if /i "%_rm%"=="D" set "RUN_MODE=D"
if /i "%_rm%"=="R" set "RUN_MODE=R"
if /i "%_rm%"=="L" set "RUN_MODE=L"
if /i "%_rm%"=="I" set "RUN_MODE=I"
if /i not "%RUN_MODE%"=="D" (
    >>"%LOGFILE%" echo === Hardening run %STAMP% ===
    >>"%LOGFILE%" echo [%TIME%] RUN_MODE = %RUN_MODE%
    >>"%LOGFILE%" echo Build=%BUILD% Edition=%EDITION% Domain=%DOMAINED% ConsoleUser=%CONSOLEUSER%
    >>"%LOGFILE%" echo Devices BT=%HAS_BT% CAM=%HAS_CAM% MIC=%HAS_MIC% OD=%HAS_OD%
    >>"%LOGFILE%" echo Firmware SecureBoot=%SB_STATE% TPM=%TPM_STATE%
)

if /i "%RUN_MODE%"=="L" goto :show_list
if /i "%RUN_MODE%"=="R" goto :revert_mode

:after_mode_menu
if /i "%RUN_MODE%"=="D" (
    echo  DRY-RUN ENABLED: no registry keys, services, boot entries, or logs will be modified.
    goto :after_backup
)

md "%BK%" >nul 2>&1
echo Backing up affected registry trees to %BK% ...
for %%K in (
    "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL"
    "HKLM\SYSTEM\CurrentControlSet\Control\Lsa"
    "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest"
    "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management"
    "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Kernel"
    "HKLM\SYSTEM\CurrentControlSet\Control\CrashControl"
    "HKLM\SYSTEM\CurrentControlSet\Control\CI\Config"
    "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard"
    "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server"
    "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance"
    "HKLM\SYSTEM\CurrentControlSet\Control\WMI\AutoLogger\AutoLogger-Diagtrack-Listener"
    "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer"
    "HKLM\SYSTEM\CurrentControlSet\Services\LanmanWorkstation"
    "HKLM\SYSTEM\CurrentControlSet\Services\NetBT"
    "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache"
    "HKLM\SYSTEM\CurrentControlSet\Services\LDAP"
    "HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters"
    "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon"
    "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Virtualization"
    "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Policies\System"
    "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Policies\Explorer"
    "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad"
    "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\WlanSvc"
    "HKLM\SOFTWARE\Microsoft\Windows Script Host\Settings"
    "HKLM\SOFTWARE\Microsoft\WlanSvc\ParameterSets"
    "HKLM\SOFTWARE\Policies\Microsoft\Windows"
    "HKLM\SOFTWARE\Policies\Microsoft\Windows Explorer"
    "HKLM\SOFTWARE\Policies\Microsoft\Windows NT"
    "HKLM\SOFTWARE\Policies\Microsoft\Edge"
    "HKLM\SOFTWARE\Policies\Microsoft\Dsh"
    "HKLM\SOFTWARE\Policies\Microsoft\SQMClient"
    "HKLM\SOFTWARE\Policies\Microsoft\InputPersonalization"
    "HKLM\SOFTWARE\Policies\Microsoft\FindMyDevice"
    "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
    "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
    "HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy"
    "HKCU\Software\Microsoft\Clipboard"
    "HKCU\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy"
    "HKCU\Control Panel\International\User Profile"
    "HKCU\System\GameConfigStore"
    "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR"
    "HKCU\Software\Policies\Microsoft\Office"
    "HKLM\Software\Policies\Microsoft\Office"
) do call :export "%%~K"

call :reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore" /v SystemRestorePointCreationFrequency /t REG_DWORD /d 0 /f
powershell.exe -NoProfile -Command "try{Enable-ComputerRestore -Drive ($env:SystemDrive+'\') -EA Stop; Checkpoint-Computer -Description 'Hardening' -RestorePointType 'MODIFY_SETTINGS' -EA Stop}catch{exit 1}" >nul 2>&1
call :log "System Restore point" %errorlevel%
:after_backup

rem ===========================================================================
rem SECTION 01 - TLS / SCHANNEL
rem ===========================================================================
echo.
echo ===========================================================================
echo [01] TLS / SCHANNEL
echo ===========================================================================
echo  TIER 1 ITEM 3: TLS protocol floor rejects old peers - Hyper-V VMs older
echo  than 2012, Win7/2008R2 hosts, old NAS/printers/IPMI, old VPN appliances and
echo  legacy TLS 1.0 line-of-business apps may stop working.
echo  Always applied: 2048-bit DH/RSA, weak ciphers off, MD5/SHA-1 off,
echo  SSL 2.0/3.0 + TLS 1.0/1.1 + DTLS 1.0 off, renegotiation off, SCSV on,
echo  .NET strong crypto, DTLS 1.2 + TLS 1.3 enabled where supported.
echo.
call :ask TLS_OK "Apply strict TLS hardening (may break old devices/apps)?" Y

set "KEX=HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\KeyExchangeAlgorithms"
set "SCH=HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL"

if /i "%TLS_OK%"=="Y" (
    call :reg add "%KEX%\Diffie-Hellman" /v ServerMinKeyBitLength /t REG_DWORD /d 2048 /f
    call :reg add "%KEX%\Diffie-Hellman" /v ClientMinKeyBitLength /t REG_DWORD /d 2048 /f
    call :reg add "%KEX%\PKCS" /v ServerMinKeyBitLength /t REG_DWORD /d 2048 /f
    call :reg add "%KEX%\PKCS" /v ClientMinKeyBitLength /t REG_DWORD /d 2048 /f
    for %%C in (
        "RC2 40/128" "RC2 56/128" "RC2 128/128"
        "RC4 128/128" "RC4 64/128" "RC4 56/128" "RC4 40/128"
        "DES 56/56" "Triple DES 168" "Triple DES 168/168" "NULL"
    ) do call :reg add "%SCH%\Ciphers\%%~C" /v Enabled /t REG_DWORD /d 0 /f
    call :reg add "%SCH%\Hashes\MD5" /v Enabled /t REG_DWORD /d 0 /f
    call :reg add "%SCH%\Hashes\SHA" /v Enabled /t REG_DWORD /d 0 /f
    for %%P in ("SSL 2.0" "SSL 3.0" "TLS 1.0" "TLS 1.1" "DTLS 1.0") do (
        for %%R in (Server Client) do (
            call :reg add "%SCH%\Protocols\%%~P\%%R" /v Enabled /t REG_DWORD /d 0 /f
            call :reg add "%SCH%\Protocols\%%~P\%%R" /v DisabledByDefault /t REG_DWORD /d 1 /f
        )
    )
    call :reg add "%SCH%" /v AllowInsecureRenegoClients /t REG_DWORD /d 0 /f
    call :reg add "%SCH%" /v AllowInsecureRenegoServers /t REG_DWORD /d 0 /f
    call :reg add "%SCH%" /v DisableRenegoOnServer /t REG_DWORD /d 1 /f
    call :reg add "%SCH%" /v DisableRenegoOnClient /t REG_DWORD /d 1 /f
    call :reg add "%SCH%" /v UseScsvForTls /t REG_DWORD /d 1 /f
    for %%N in (
        "HKLM\SOFTWARE\Microsoft\.NETFramework\v2.0.50727"
        "HKLM\SOFTWARE\WOW6432Node\Microsoft\.NETFramework\v2.0.50727"
        "HKLM\SOFTWARE\Microsoft\.NETFramework\v4.0.30319"
        "HKLM\SOFTWARE\WOW6432Node\Microsoft\.NETFramework\v4.0.30319"
    ) do (
        call :reg add "%%~N" /v SchUseStrongCrypto /t REG_DWORD /d 1 /f
        call :reg add "%%~N" /v SystemDefaultTlsVersions /t REG_DWORD /d 1 /f
    )
    call :ps "$b=[Environment]::OSVersion.Version.Build; if($b -ge 14393){'Server','Client'|ForEach-Object{$p='HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\DTLS 1.2\'+$_;New-Item -Path $p -Force|Out-Null;Set-ItemProperty -Path $p -Name 'Enabled' -Value 1 -Type DWord;Set-ItemProperty -Path $p -Name 'DisabledByDefault' -Value 0 -Type DWord}}; if($b -ge 22000){'Server','Client'|ForEach-Object{$p='HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\TLS 1.3\'+$_;New-Item -Path $p -Force|Out-Null;Set-ItemProperty -Path $p -Name 'Enabled' -Value 1 -Type DWord;Set-ItemProperty -Path $p -Name 'DisabledByDefault' -Value 0 -Type DWord}}" "Enable DTLS 1.2 / TLS 1.3 where supported"
)
call :log "SECTION 01 TLS/SCHANNEL" 0

rem ===========================================================================
rem SECTION 02 - SMB / NETBIOS / LEGACY NETWORK
rem ===========================================================================
echo.
echo ===========================================================================
echo [02] SMB / NETBIOS / LEGACY NETWORK
echo ===========================================================================
echo  TIER 1 ITEM 11: disabling SMBv1, NetBIOS, admin shares, SMB signing and
echo  NTLMv1 breaks SMBv1-only NAS/printers/scanners, admin shares (C$, PsExec,
echo  some backup agents), NTLMv1-only devices and legacy LAN name discovery.
echo.
call :ask LEGACYNET "Apply legacy network hardening (SMBv1/NetBIOS/signing/NTLMv1 off)?" Y

if /i "%LEGACYNET%"=="Y" (
    call :ps "Get-WindowsOptionalFeature -Online|?{$_.FeatureName -match '^SMB1Protocol' -and $_.State -ne 'Disabled'}|Disable-WindowsOptionalFeature -Online -NoRestart -WarningAction SilentlyContinue|out-null" "Disable SMB1Protocol optional feature"
    call :svc_off mrxsmb10
    call :cmd sc.exe config lanmanworkstation depend= bowser/mrxsmb20/nsi
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v SMBv1 /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v AutoShareWks /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" /v RestrictNullSessAccess /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v LmCompatibilityLevel /t REG_DWORD /d 5 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v restrictanonymoussam /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v restrictanonymous /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v EveryoneIncludesAnonymous /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v TurnOffAnonymousBlock /t REG_DWORD /d 1 /f
    call :ps "gci 'HKLM:\SYSTEM\CurrentControlSet\Services\NetBT\Parameters\Interfaces'|%%{ sp $_.PSPath NetbiosOptions 2 }" "Disable NetBIOS over TCP/IP on interfaces"
    call :ps "try{Set-SmbServerConfiguration -EnableSecuritySignature $true -Force}catch{}; try{Set-SmbServerConfiguration -RequireSecuritySignature $true -Force}catch{}; try{Set-SmbServerConfiguration -DisableCompression $true -Force}catch{}; try{Set-SmbClientConfiguration -EnableSecuritySignature $true -RequireSecuritySignature $true -EnableInsecureGuestLogon $false -Force}catch{}; try{Set-SmbClientConfiguration -DisableCompression $true -Force}catch{}" "Enforce SMB signing and disable compression/insecure guest logon"
)
call :log "SECTION 02 legacy network" 0

rem ===========================================================================
rem SECTION 03 - DNS / NAME RESOLUTION
rem ===========================================================================
echo.
echo ===========================================================================
echo [03] DNS / NAME RESOLUTION
echo ===========================================================================
echo  TIER 1 ITEM 8: DoH policy.
echo    Y = Require encrypted DNS, no plaintext fallback - if your resolver has no
echo        DoH template this WILL break name resolution and you lose internet.
echo    O = Opportunistic DoH - safe default, falls back to plaintext DNS.
echo    S = Skip.
echo  Always applied: LLMNR off, mDNS off, WPAD off, IPv6 privacy extensions on.
echo.
call :ask3 DOH_MODE "Choose Y/O/S" O "Y O S"
set "DOH_VAL="
if /i "%DOH_MODE%"=="Y" set "DOH_VAL=3"
if /i "%DOH_MODE%"=="O" set "DOH_VAL=2"
echo.
call :ask TUNNEL_OFF "Disable IPv6 transition interfaces (Teredo, ISATAP, 6to4)?" N

call :ps "Set-NetIPv6Protocol -RandomizeIdentifiers Enabled -UseTemporaryAddresses Enabled -ErrorAction SilentlyContinue" "Enable IPv6 privacy extensions"
if /i "%TUNNEL_OFF%"=="Y" (
    call :cmd netsh.exe interface teredo set state disabled
    call :cmd netsh.exe interface isatap set state disabled
    call :cmd netsh.exe interface 6to4 set state disabled
)
call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" /v EnableMulticast /t REG_DWORD /d 0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" /v EnableMDNS /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings\Wpad" /v WpadLeaseTime /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings" /v AutoDetect /t REG_DWORD /d 0 /f
if defined DOH_VAL call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" /v EnableAutoDoh /t REG_DWORD /d %DOH_VAL% /f
call :log "SECTION 03 DNS/DoH" 0

rem ===========================================================================
rem SECTION 04 - KERNEL / MITIGATIONS / VIRTUALIZATION SECURITY
rem ===========================================================================
echo.
echo ===========================================================================
echo [04] KERNEL / MITIGATIONS / VIRTUALIZATION SECURITY
echo ===========================================================================
echo  TIER 1 ITEM 4: VBS + HVCI + Credential Guard. Needs VT-x/AMD-V + SLAT.
echo    Y = Enable, recoverable Credential Guard  (LsaCfgFlags=2)
echo    L = Enable, UEFI-LOCKED Credential Guard  (LsaCfgFlags=1)
echo        Once LOCKED you cannot turn it off without clearing a UEFI variable.
echo    N = Skip.
echo  May break: VMware/VirtualBox nested virtualization, Android emulators, some
echo  anti-cheat and some third-party AV/drivers.
echo.
call :ask3 VBS_MODE "Choose Y/L/N" N "Y L N"
set "VBS_ON=0"
set "LSACFG="
if /i "%VBS_MODE%"=="Y" (set "VBS_ON=1" & set "LSACFG=2")
if /i "%VBS_MODE%"=="L" (set "VBS_ON=1" & set "LSACFG=1")

echo.
echo  Crash dump mode (CrashDumpEnabled):
echo    7 = Automatic / complete / kernel dump options enabled
echo    2 = Kernel memory dump only
echo    0 = Disabled (no crash dumps written)
call :ask3 CRASH_MODE "Choose 7/2/0" 7 "7 2 0"
set "CRASH_VAL=7"
if "%CRASH_MODE%"=="0" set "CRASH_VAL=0"
if "%CRASH_MODE%"=="2" set "CRASH_VAL=2"
if "%CRASH_MODE%"=="7" set "CRASH_VAL=7"

echo.
echo  Kernel-mode hardware-enforced stack protection (Shadow Stack): helps block
echo  return-oriented programming on supported CPUs and Windows builds.
call :ask SHADOW_STACK "Enable kernel-mode hardware-enforced stack protection?" N

echo.
echo  TIER 2 ITEM 29: test signing + kernel debug off in boot config.
echo  Breaks driver development and kernel debugging.
call :ask BOOT_OK "Apply boot hardening (testsigning no, debug no, DEP OptIn)?" Y

echo.
echo  Exploit Protection system mitigations - DEP, SEHOP, CFG, ASLR (BottomUp +
echo  HighEntropy), TerminateOnError. Reversible in Windows Security ^> App and
echo  browser control ^> Exploit protection. TerminateOnError can close an app
echo  that triggers a mitigation - some legacy software may exit.
call :ask EXP_MIT "Apply Exploit Protection system mitigations?" Y

echo.
echo  Always-on kernel hardening: Spectre/Meltdown mitigations, SEHOP, driver
echo  blocklist, memory dump configured.
echo  TIER 2 ITEM 36 NOTE: the Vulnerable Driver Blocklist can block old but
echo  legitimate drivers.
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v FeatureSettingsOverrideMask /t REG_DWORD /d 3 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v FeatureSettingsOverride /t REG_DWORD /d 0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" /v ClearPageFileAtShutdown /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Virtualization" /v MinVmVersionForCpuBasedMitigations /t REG_SZ /d 1.0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\kernel" /v DisableExceptionChainValidation /t REG_DWORD /d 0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\CI\Config" /v VulnerableDriverBlocklistEnable /t REG_DWORD /d 1 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\CrashControl" /v CrashDumpEnabled /t REG_DWORD /d %CRASH_VAL% /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\MitigationOptions" /v MitigationOptions /t REG_SZ /d 1000000000000 /f

if /i "%SHADOW_STACK%"=="Y" (
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KernelShadowStack" /v Enabled /t REG_DWORD /d 1 /f
)
if "%VBS_ON%"=="1" (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard" /v EnableVirtualizationBasedSecurity /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard" /v LsaCfgFlags /t REG_DWORD /d %LSACFG% /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity" /v Enabled /t REG_DWORD /d 1 /f
)
if /i "%BOOT_OK%"=="Y" (
    call :cmd bcdedit.exe /set {current} testsigning no
    call :cmd bcdedit.exe /set {current} debug no
    call :cmd bcdedit.exe /set {current} nx OptIn
)
if /i "%EXP_MIT%"=="Y" (
    call :ps "Set-ProcessMitigation -System -Enable DEP,SEHOP,CFG,BottomUp,HighEntropy,TerminateOnError -EA SilentlyContinue" "Apply system Exploit Protection mitigations"
)
call :log "SECTION 04 kernel/VBS/boot/exploit protection" 0

rem ===========================================================================
rem SECTION 05 - ACCOUNTS / LOGON / UAC / CREDENTIALS
rem ===========================================================================
echo.
echo ===========================================================================
echo [05] ACCOUNTS / LOGON / UAC / CREDENTIALS
echo ===========================================================================
echo  Always applied: NoLMHash, WDigest off, RunAsPPL, NTLM traffic auditing,
echo  Guest disabled, UAC on Secure Desktop, admin enumeration off, password
echo  reveal off, RestrictRemoteCreds, MSA sign-in blocked,
echo  LocalAccountTokenFilterPolicy=0, and local Administrators audit to log.
echo  TIER 2 ITEMS 35/37/38 NOTE: RunAsPPL can affect AV hooking LSASS;
echo  DisableDomainCreds can break some SSO; NoConnectedUser blocks adding an MSA.
echo  TIER 2 ITEM 25 + 26: password policy (min 14, unique 24, lockout 5/15)
echo  and 15-minute idle auto-lock. Skipped on domain-joined PCs.
echo.
echo  Outbound NTLM traffic to remote servers (RestrictSendingNTLMTraffic):
echo    2 = Block outbound NTLM (can break legacy NAS/SMB/WebDAV without Kerberos)
echo    1 = Audit only
echo    0 = Allow
call :ask3 NTLM_OUT "Choose outbound NTLM mode 2/1/0" 2 "2 1 0"
set "NTLM_OUT_VAL=2"
if "%NTLM_OUT%"=="0" set "NTLM_OUT_VAL=0"
if "%NTLM_OUT%"=="1" set "NTLM_OUT_VAL=1"
if "%NTLM_OUT%"=="2" set "NTLM_OUT_VAL=2"
echo.
call :ask3 NTLM_IN "Restrict incoming NTLM (0=Allow, 1=Audit, 2=Deny)" 1 "0 1 2"
set "NTLM_IN_VAL=1"
if "%NTLM_IN%"=="0" set "NTLM_IN_VAL=0"
if "%NTLM_IN%"=="1" set "NTLM_IN_VAL=1"
if "%NTLM_IN%"=="2" set "NTLM_IN_VAL=2"
echo.
call :ask ACC_POLICY "Apply password policy + 15-min idle lock?" Y
echo.
echo  TIER 1 ITEM 13: disabling built-in Administrator account.
echo  Skipped if the console user or elevated user is Administrator.
call :ask ADMIN_OFF "Disable built-in Administrator account?" N
echo.
echo  TIER 1 ITEM 14: removing autologon credentials.
echo  Breaks kiosk / HTPC / lab machines that rely on autologon.
call :ask AUTOLOGON "Remove autologon credentials (DefaultUserName/DefaultPassword)?" Y

call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v NoLMHash /t REG_DWORD /d 1 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v ClearTextPassword /t REG_DWORD /d 0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v RunAsPPL /t REG_DWORD /d 1 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v DisableDomainCreds /t REG_DWORD /d 1 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" /v SCENoApplyLegacyAuditPolicy /t REG_DWORD /d 1 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" /v AuditReceivingNTLMTraffic /t REG_DWORD /d 2 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" /v AuditSendingNTLMTraffic /t REG_DWORD /d 2 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" /v RestrictSendingNTLMTraffic /t REG_DWORD /d %NTLM_OUT_VAL% /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" /v RestrictReceivingNTLMTraffic /t REG_DWORD /d %NTLM_IN_VAL% /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest" /v UseLogonCredential /t REG_DWORD /d 0 /f
call :cmd net.exe user Guest /active:no

set "SYS=HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System"
call :reg add "%SYS%" /v ConsentPromptBehaviorAdmin /t REG_DWORD /d 2 /f
call :reg add "%SYS%" /v PromptOnSecureDesktop /t REG_DWORD /d 1 /f
call :reg add "%SYS%" /v EnumerateAdministrators /t REG_DWORD /d 0 /f
call :reg add "%SYS%" /v DisableCAD /t REG_DWORD /d 0 /f
call :reg add "%SYS%" /v NoConnectedUser /t REG_DWORD /d 3 /f
call :reg add "%SYS%" /v BlockUserFromShowingAccountDetailsOnSignin /t REG_DWORD /d 1 /f
call :reg add "%SYS%" /v LocalAccountTokenFilterPolicy /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CredUI" /v DisablePasswordReveal /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CredentialsDelegation" /v RestrictRemoteCreds /t REG_DWORD /d 1 /f

if /i not "%RUN_MODE%"=="D" (
    call :ps "Get-LocalGroupMember -Group 'Administrators' -EA SilentlyContinue | Select-Object Name,ObjectClass,PrincipalSource | Out-String" "Audit local Administrators group members"
)

if /i "%ACC_POLICY%"=="Y" (
    call :reg add "%SYS%" /v InactivityTimeoutSecs /t REG_DWORD /d 900 /f
    if "%DOMAINED%"=="0" call :cmd net.exe accounts /minpwlen:14 /uniquepw:24 /lockoutthreshold:5 /lockoutduration:15 /lockoutwindow:15
)
if /i "%ADMIN_OFF%"=="Y" (
    if /i not "%CONSOLEUSER%"=="Administrator" (
        if /i not "%USERNAME%"=="Administrator" call :cmd net.exe user Administrator /active:no
    )
)
if /i "%AUTOLOGON%"=="Y" (
    call :reg delete "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v DefaultPassword /f
    call :reg delete "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v DefaultUserName /f
    call :reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v AutoAdminLogon /t REG_SZ /d 0 /f
)
call :log "SECTION 05 accounts/logon/UAC" 0

rem ===========================================================================
rem SECTION 06 - REMOTE ACCESS
rem ===========================================================================
echo.
echo ===========================================================================
echo [06] REMOTE ACCESS
echo ===========================================================================
echo  TIER 1 ITEM 2 + TIER 2 ITEM 27: disable RDP, Remote Assistance, NLA/high
echo  encryption enforced. Breaks all remote desktop access to this machine.
call :ask RDP_OFF "Disable Remote Desktop and Remote Assistance?" Y
echo.
echo  TIER 1 ITEM 7 + TIER 2 ITEMS 19/20/28: disable WinRM, Remote Registry,
echo  WebClient (WebDAV), RPC Locator, RPC restrictions. Breaks PowerShell
echo  Remoting, SCCM/Ansible over WinRM, remote inventory, WebDAV and
echo  SharePoint mapped drives, and some legacy RPC apps.
call :ask REMOTEMGMT "Disable WinRM + Remote Registry + WebClient + RPC hardening?" Y

if /i "%RDP_OFF%"=="Y" (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services" /v AllowBasic /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services" /v fDenyTSConnections /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" /v UserAuthentication /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" /v MinEncryptionLevel /t REG_DWORD /d 3 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance" /v fAllowToGetHelp /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance" /v fAllowFullControl /t REG_DWORD /d 0 /f
)
if /i "%REMOTEMGMT%"=="Y" (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WinRM\Client" /v AllowBasic /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WinRM\Service" /v AllowBasic /t REG_DWORD /d 0 /f
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Rpc" /v RestrictRemoteClients /t REG_DWORD /d 1 /f
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Rpc" /v EnableAuthEpResolution /t REG_DWORD /d 1 /f
    for %%S in (WinRM RemoteRegistry WebClient RpcLocator) do call :svc_off "%%S"
)
call :log "SECTION 06 remote access" 0

rem ===========================================================================
rem SECTION 07 - DEVICES / PRINTING / REMOVABLE MEDIA
rem ===========================================================================
echo.
echo ===========================================================================
echo [07] DEVICES / PRINTING / REMOVABLE MEDIA
echo ===========================================================================
echo  TIER 1 ITEM 1: disabling the Print Spooler eliminates PrintNightmare but
echo  breaks ALL printing, Microsoft Print to PDF, scan-to-PC, label printers.
call :ask SPOOLER_OFF "Disable Print Spooler (breaks all printing)?" N
echo.
echo  TIER 1 ITEM 9: disabling hibernation removes hiberfil.sys but breaks
echo  hibernation and Fast Startup.
call :ask HIBER_OFF "Disable hibernation (breaks Fast Startup)?" Y
echo.
echo  TIER 1 ITEM 10: blocking executables from USB/removable storage.
echo  Breaks portable apps and installers run from flash drives.
call :ask USB_BLOCK "Block executable execution from USB/removable storage?" Y
echo.
echo  TIER 1 ITEMS 17/18: Kernel DMA Protection device enumeration block.
echo  Breaks Thunderbolt docks, eGPUs, and some capture cards.
call :ask DEVICE_HARD "Apply DMA enumeration block?" Y

if /i "%SPOOLER_OFF%"=="Y" call :svc_off Spooler
call :svc_off Fax

if /i "%HIBER_OFF%"=="Y" call :cmd powercfg.exe /hibernate off

if /i "%USB_BLOCK%"=="Y" (
    for %%U in ("{53f5630d-b6bf-11d0-94f2-00a0c91efb8b}" "{53f56307-b6bf-11d0-94f2-00a0c91efb8b}") do (
        call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices\%%~U" /v Deny_Execute /t REG_DWORD /d 1 /f
    )
)
if /i "%DEVICE_HARD%"=="Y" (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Kernel DMA Protection" /v DeviceEnumerationPolicy /t REG_DWORD /d 0 /f
)
call :log "SECTION 07 devices/printing/USB" 0

rem ===========================================================================
rem SECTION 08 - WIRELESS / MEDIA / GAMING
rem ===========================================================================
echo.
echo ===========================================================================
echo [08] WIRELESS / MEDIA / GAMING
echo ===========================================================================
if "%HAS_BT%"=="1" (
    echo  TIER 1 ITEM 5: disabling Bluetooth support service breaks the entire
    echo  Bluetooth stack - headphones, mice, keyboards, controllers, BLE.
    call :ask BT_OFF "Disable Bluetooth support service?" N
) else (
    echo  No Bluetooth radio detected - skipping Bluetooth prompt and service change.
    set "BT_OFF=N"
    if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] SECTION 08 Bluetooth skipped - no radio
)
echo.
echo  TIER 1 ITEM 6 + TIER 2 ITEM 21: disable Xbox services and UPnP/SSDP.
echo  Breaks Xbox app, Game Pass, cloud gaming, DLNA and media streaming.
call :ask XBOX_OFF "Disable Xbox services + UPnP/SSDP?" Y
echo.
echo  TIER 2 ITEM 32: prevent simultaneous network connections.
echo  Can break WiFi + hotspot or Ethernet + WiFi setups.
call :ask MINCONN "Enable fMinimizeConnections (one network at a time)?" N

if /i "%BT_OFF%"=="Y" call :svc_off bthserv
if /i "%XBOX_OFF%"=="Y" (
    for %%S in (upnphost SSDPSRV XblAuthManager XblGameSave XboxNetApiSvc WMPNetworkSvc) do call :svc_off "%%S"
)
if /i "%MINCONN%"=="Y" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WcmSvc\GroupPolicy" /v fMinimizeConnections /t REG_DWORD /d 1 /f
call :log "SECTION 08 wireless/media/gaming" 0

rem ===========================================================================
rem SECTION 09 - SCRIPTING / OFFICE / LEGACY FEATURES
rem ===========================================================================
echo.
echo ===========================================================================
echo [09] SCRIPTING / OFFICE / LEGACY FEATURES
echo ===========================================================================
echo  TIER 1 ITEM 15: disabling Windows Script Host blocks .vbs/.js/.wsf malware
echo  but breaks legacy login scripts and old vendor installers.
call :ask WSH_OFF "Disable Windows Script Host?" Y
echo.
echo  Local execution control: disabling .hta (HTML Application) execution can
echo  break legacy HTML-based tools or old installers.
call :ask STRICT_EXEC "Block .hta script/application execution?" N
echo.
echo  TIER 1 ITEM 16: blocking Office macros from the internet.
echo  Breaks legitimate macro-enabled files downloaded from email/SharePoint.
call :ask OFFICE_MACRO "Block Office macros from internet content?" Y
set "MACRO_SCOPE=A"
if /i "%OFFICE_MACRO%"=="Y" (
    echo.
    echo  Office macro scope:
    echo    A = All Office apps ^(Word, Excel, PowerPoint, Access, Publisher, Visio, Project^)
    echo    C = Core apps only ^(Word, Excel, PowerPoint^)
    call :ask3 MACRO_SCOPE "Choose A/C" A "A C"
)
echo.
echo  TIER 2 ITEM 30 + 31: remove PowerShell v2 and legacy features/capabilities
echo  (Telnet, TFTP, SNMP client, RAS CMAK, RIP listener, SmbDirect,
echo  WCF-TCP-PortSharing45). Breaks PSv2-dependent scripts, TFTP firmware
echo  upgrades, SNMP monitoring, old VPN connections, RDMA/SMB Direct.
call :ask LEGACY_FEAT "Remove PowerShell v2 + legacy features/capabilities?" Y

if /i "%WSH_OFF%"=="Y" call :reg add "HKLM\SOFTWARE\Microsoft\Windows Script Host\Settings" /v Enabled /t REG_DWORD /d 0 /f
if /i "%STRICT_EXEC%"=="Y" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Internet Explorer\Restrictions" /v DisableHTA /t REG_DWORD /d 1 /f
if /i "%OFFICE_MACRO%"=="Y" (
    set "MACRO_APPS=Word Excel PowerPoint Access Publisher Visio Project"
    if /i "%MACRO_SCOPE%"=="C" set "MACRO_APPS=Word Excel PowerPoint"
    for %%H in (HKCU HKLM) do (
        for %%V in (15.0 16.0) do (
            for %%A in (%MACRO_APPS%) do (
                call :reg add "%%H\Software\Policies\Microsoft\Office\%%V\%%A\Security" /v blockcontentexecutionfrominternet /t REG_DWORD /d 1 /f
            )
        )
    )
)
if /i "%LEGACY_FEAT%"=="Y" (
    call :ps "'TelnetClient','TFTP','WCF-TCP-PortSharing45','SmbDirect','MicrosoftWindowsPowerShellV2','MicrosoftWindowsPowerShellV2Root'|%%{ Get-WindowsOptionalFeature -FeatureName $_ -Online -EA SilentlyContinue|?{$_.State -ne 'Disabled'}|Disable-WindowsOptionalFeature -Online -NoRestart -WarningAction SilentlyContinue|out-null }" "Disable legacy optional Windows features"
    call :ps "'RasCMAK.Client*','RIP.Listener*','SNMP.Client*','WMI-SNMP-Provider.Client*'|%%{ Get-WindowsCapability -Online -Name $_ -EA SilentlyContinue|?{$_.State -eq 'Installed'}|Remove-WindowsCapability -Online -EA SilentlyContinue|out-null }" "Remove legacy Windows capabilities"
)
call :log "SECTION 09 scripting/office/legacy" 0

rem ===========================================================================
rem SECTION 10 - PRIVACY / TELEMETRY / AI / FOOTPRINT
rem ===========================================================================
echo.
echo ===========================================================================
echo [10] PRIVACY / TELEMETRY / AI / FOOTPRINT
echo ===========================================================================
echo  Applied silently - TIER 3: telemetry, AI, suggestions/tips, recent files/
echo  Jump Lists, and extra non-Defender telemetry scheduled tasks.
echo  TIER 2 ITEM 39 NOTE: Delivery Optimization peer sharing off slows LAN
echo  update sharing slightly.
echo  TIER 2 ITEM 40 NOTE: Windows Error Reporting off means no crash uploads.
echo  TIER 2 ITEM 33 NOTE: location off breaks Weather/Maps/Find My Device.
echo.
call :ask FOOTPRINT_SVC "Disable SysMain and Windows Search indexing services (WSearch)?" N
echo.
call :ask CLEAR_MRU "Clear current user's Recent / Jump-List cache once now?" N

call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v AllowTelemetry /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" /v DoNotShowFeedbackNotifications /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableWindowsConsumerFeatures /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableWindowsSpotlightFeatures /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableSoftLanding /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" /v DisableCloudOptimizedContent /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\SQMClient\Windows" /v CEIPEnable /t REG_DWORD /d 0 /f
call :reg add "HKLM\SYSTEM\CurrentControlSet\Control\WMI\AutoLogger\AutoLogger-Diagtrack-Listener" /v Start /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v DisableWebSearch /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v ConnectedSearchUseWeb /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v AllowCortanaAboveLock /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v AllowCortana /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v AllowCloudSearch /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Feeds" /v EnableFeeds /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Dsh" /v AllowNewsAndInterests /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" /v DODownloadMode /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting" /v Disabled /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo" /v DisabledByGroupPolicy /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors" /v DisableLocation /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization" /v NoLockScreenCamera /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v DisableLockScreenAppNotifications /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v NoLockScreenNotifications /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows Explorer" /v NoWebServices /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\WPN" /v DisableWpnRegistry /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v AllowCrossDeviceClipboard /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v AllowClipboardHistory /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v EnableActivityFeed /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v PublishUserActivities /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v UploadUserActivities /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\SettingSync" /v DisableSettingSync /t REG_DWORD /d 2 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\SettingSync" /v DisableSettingSyncUserOverride /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\FindMyDevice" /v AllowFindMyDevice /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\TabletPC" /v PreventHandwritingDataSharing /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\InputPersonalization" /v AllowInputPersonalization /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\InputPersonalization" /v RestrictImplicitTextCollection /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\InputPersonalization" /v RestrictImplicitInkCollection /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WCN\UI" /v DisableWcnUi /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WCN\Registrars" /v EnableRegistrars /t REG_DWORD /d 0 /f
for %%W in (DisableFlashConfigRegistrar DisableInBand802DOT11Registrar DisableUPnPRegistrar DisableWPDRegistrar) do (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WCN\Registrars" /v %%W /t REG_DWORD /d 1 /f
)
call :reg add "HKLM\SOFTWARE\Microsoft\WlanSvc\ParameterSets" /v AutoConnectAllowedOEM /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Privacy" /v TailoredExperiencesWithDiagnosticDataEnabled /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Clipboard" /v CloudClipboardAutomaticUpload /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Clipboard" /v EnableClipboardHistory /t REG_DWORD /d 0 /f
call :reg add "HKCU\SOFTWARE\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy" /v HasAccepted /t REG_DWORD /d 0 /f
call :reg add "HKCU\Control Panel\International\User Profile" /v HttpAcceptLanguageOptOut /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v NoRecentDocsHistory /t REG_DWORD /d 1 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_TrackDocs /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338388Enabled /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-338389Enabled /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" /v SubscribedContent-310093Enabled /t REG_DWORD /d 0 /f
if %BUILD_NUM% GEQ 22000 (
    call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot" /v TurnOffWindowsCopilot /t REG_DWORD /d 1 /f
)
for %%S in (DiagTrack dmwappushservice lfsvc RetailDemo MapsBroker) do call :svc_off "%%S"
if /i "%FOOTPRINT_SVC%"=="Y" (
    for %%S in (SysMain WSearch) do call :svc_off "%%S"
)
if /i "%CLEAR_MRU%"=="Y" (
    call :ps "Get-ChildItem -Path \"$env:APPDATA\Microsoft\Windows\Recent\" -Force -EA SilentlyContinue | Remove-Item -Recurse -Force -EA SilentlyContinue" "Clear current user Recent and Jump-List cache"
)
call :ps "gci 'HKLM:\SYSTEM\CurrentControlSet\Services'|?{$_.Name -like 'cbdhsvc*' -or $_.Name -like 'cbdhsvc_*'}|%%{ sc.exe stop $_.Name 2>$null|out-null; sp $_.PSPath Start 4 }" "Disable clipboard user services (cbdhsvc*)"
for %%T in (
    "\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser"
    "\Microsoft\Windows\Application Experience\ProgramDataUpdater"
    "\Microsoft\Windows\Application Experience\StartupAppTask"
    "\Microsoft\Windows\Customer Experience Improvement Program\Consolidator"
    "\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip"
    "\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask"
) do call :cmd schtasks.exe /change /tn "%%~T" /disable
call :log "SECTION 10 privacy/telemetry/footprint" 0

rem ===========================================================================
rem SECTION 10b - FEATURE TOGGLES (Tier 3, silent)
rem ===========================================================================
echo.
echo ===========================================================================
echo [10b] FEATURE TOGGLES
echo ===========================================================================
echo  Applied silently - TIER 3: Game DVR, Insider builds, Start recommendations,
echo  Search highlights, Phone Link, Nearby Sharing, Recall.
echo.
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" /v AllowGameDVR /t REG_DWORD /d 0 /f
call :reg add "HKCU\System\GameConfigStore" /v GameDVR_Enabled /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\GameDVR" /v AppCaptureEnabled /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds" /v AllowBuildPreview /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v HideRecommendedSection /t REG_DWORD /d 1 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_IrisRecommendations /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" /v EnableDynamicContentInWSB /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" /v EnableMmx /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\NearbyShare" /v DisableNearbySharing /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" /v AllowRecallEnablement /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" /v DisableAIDataAnalysis /t REG_DWORD /d 1 /f
call :log "SECTION 10b feature toggles" 0

rem ===========================================================================
rem SECTION 11 - APP PRIVACY PERMISSIONS (conditional on hardware/app presence)
rem ===========================================================================
echo.
echo ===========================================================================
echo [11] APP PRIVACY PERMISSIONS
echo ===========================================================================
echo  TIER 1 ITEM 12 + TIER 2 ITEM 34: denying background apps and app
echo  permissions breaks Mail/Calendar/Teams/WhatsApp notifications and
echo  Weather/Photos/Contacts-dependent Store features.
call :ask APPPRIV "Deny background apps + app permissions?" Y
echo.
if "%HAS_OD%"=="1" (
    call :ask ONEDRIVE_OFF "Disable OneDrive file sync for all users?" N
) else (
    echo  OneDrive not installed - skipping OneDrive prompt and policy.
    set "ONEDRIVE_OFF=N"
    if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] SECTION 11 OneDrive skipped - not installed
)
echo.
if "%HAS_MIC%"=="1" (
    call :ask3 MIC_VAL "Microphone: Y=Deny / N=Force Allow / S=Skip" S "Y N S"
) else (
    echo  No microphone detected - skipping microphone prompt.
    set "MIC_VAL=S"
    if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] SECTION 11 microphone skipped - none present
)
if "%HAS_CAM%"=="1" (
    call :ask3 CAM_VAL "Camera: Y=Deny / N=Force Allow / S=Skip" S "Y N S"
) else (
    echo  No camera detected - skipping camera prompt.
    set "CAM_VAL=S"
    if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] SECTION 11 camera skipped - none present
)

if /i "%APPPRIV%"=="Y" (
    for %%P in (
        LetAppsRunInBackground LetAppsAccessLocation LetAppsAccessContacts
        LetAppsAccessCalendar LetAppsAccessCallHistory LetAppsAccessEmail
        LetAppsAccessTasks LetAppsAccessMessaging LetAppsAccessMotion
        LetAppsAccessAccountInfo LetAppsAccessPhoneCalls LetAppsAccessRadios
    ) do call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v %%P /t REG_DWORD /d 2 /f
)
if /i "%ONEDRIVE_OFF%"=="Y" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive" /v DisableFileSyncNGSC /t REG_DWORD /d 1 /f
if /i "%MIC_VAL%"=="Y" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsAccessMicrophone /t REG_DWORD /d 2 /f
if /i "%MIC_VAL%"=="N" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsAccessMicrophone /t REG_DWORD /d 1 /f
if /i "%CAM_VAL%"=="Y" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsAccessCamera /t REG_DWORD /d 2 /f
if /i "%CAM_VAL%"=="N" call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" /v LetAppsAccessCamera /t REG_DWORD /d 1 /f
call :log "SECTION 11 app privacy" 0

rem ===========================================================================
rem SECTION 12 - AUDIT / LOGGING
rem ===========================================================================
echo.
echo ===========================================================================
echo [12] AUDIT / LOGGING
echo ===========================================================================
echo  Command-line auditing, audit subcategories, event log sizes, PowerShell
echo  script block logging + transcription.
echo.
echo  Event log maximum size preset:
echo    L = Large ^(Security 200 MB / System 64 MB^)
echo    S = Standard ^(Security 64 MB / System 32 MB^)
call :ask3 LOG_SIZE "Choose L/S" L "L S"
set "SEC_SIZE=209715200"
set "SYS_SIZE=67108864"
if /i "%LOG_SIZE%"=="S" (
    set "SEC_SIZE=67108864"
    set "SYS_SIZE=33554432"
)
echo.
call :ask CLEAR_PSHIST "Clear saved PowerShell PSReadLine history files?" N

set "PSLOG=C:\ProgramData\PowerShellTranscripts"
if /i "%RUN_MODE%"=="D" (
    echo  [DRY-RUN] mkdir %PSLOG% and lock ACLs to Administrators/SYSTEM
) else (
    if not exist "%PSLOG%" md "%PSLOG%" >nul 2>&1
    icacls "%PSLOG%" /inheritance:r /grant:r "*S-1-5-32-544:(OI)(CI)F" "*S-1-5-18:(OI)(CI)F" /T /C >nul 2>&1
)
if /i "%CLEAR_PSHIST%"=="Y" (
    call :ps "$hp=Join-Path ([Microsoft.PowerShell.PSConsoleReadLine]::GetType().Assembly.GetType('Microsoft.PowerShell.PSConsoleReadLine').GetProperty('HistorySavePath').GetValue($null)) ''; if(-not $hp){$hp=Join-Path $env:APPDATA 'Microsoft\Windows\PowerShell\PSReadLine\ConsoleHost_history.txt'}; if(Test-Path $hp){Remove-Item $hp -Force -EA SilentlyContinue}" "Clear PSReadLine console history file"
)
call :ps "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force -EA SilentlyContinue" "Set LocalMachine execution policy to RemoteSigned"
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging" /v EnableScriptBlockLogging /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription" /v EnableTranscripting /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\PowerShell\Transcription" /v OutputDirectory /t REG_SZ /d "%PSLOG%" /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\Policies\System\Audit" /v ProcessCreationIncludeCmdLine_Enabled /t REG_DWORD /d 1 /f
for %%A in (
    "Process Creation"
    "Logon"
    "Sensitive Privilege Use"
    "Security Group Management"
    "User Account Management"
    "Removable Storage"
    "Policy Change"
    "System Integrity"
) do call :cmd auditpol.exe /set /subcategory:"%%~A" /success:enable /failure:enable
call :cmd wevtutil.exe sl Security /ms:%SEC_SIZE%
call :cmd wevtutil.exe sl System /ms:%SYS_SIZE%
call :log "SECTION 12 audit/logging" 0

rem ===========================================================================
rem SECTION 13 - DOMAIN-ONLY HARDENING
rem ===========================================================================
echo.
echo ===========================================================================
echo [13] DOMAIN-ONLY HARDENING
echo ===========================================================================
if not "%DOMAINED%"=="1" (
    echo  Not domain-joined - skipping Kerberos AES-only, LDAP signing/channel
    echo  binding, and cached domain logon reduction.
    if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] SECTION 13 - SKIP not domain-joined
    set "DOMAIN_OK=N"
    goto :after_domain
)
echo  TIER 2 ITEMS 22/23/24: Kerberos AES-only, LDAP signing + channel binding,
echo  cached domain logons reduced to 1.
echo  Breaks RC4-only trusts/legacy DCs, LDAP apps that do not sign, and offline
echo  logon for more than one domain user on this machine.
call :ask DOMAIN_OK "Apply domain hardening (Kerberos AES-only, LDAP signing, CachedLogonsCount=1)?" Y
if /i "%DOMAIN_OK%"=="Y" (
    call :reg add "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Kerberos\Parameters" /v SupportedEncryptionTypes /t REG_DWORD /d 24 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\LDAP" /v LdapClientIntegrity /t REG_DWORD /d 2 /f
    call :reg add "HKLM\SYSTEM\CurrentControlSet\Services\NTDS\Parameters" /v LdapEnforceChannelBinding /t REG_DWORD /d 2 /f
    call :reg add "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" /v CachedLogonsCount /t REG_SZ /d 1 /f
)
call :log "SECTION 13 domain hardening" 0
:after_domain

rem ===========================================================================
rem SECTION 14 - EXPLORER / MISC + WU DRIVER EXCLUSION
rem ===========================================================================
echo.
echo ===========================================================================
echo [14] EXPLORER / MISC
echo ===========================================================================
echo  Applied silently - TIER 3. File extensions shown, preview pane off
echo  (NTLM leak prevention), IE legacy options, Autorun/Autoplay off,
echo  MSI scripting restrictions, MOTW preserved, Edge PDF secure mode,
echo  Windows Update driver exclusion.
echo  WU DRIVER EXCLUSION NOTE: ExcludeWUDriversInQualityUpdate=1 means Windows
echo  Update no longer offers optional drivers - install vendor drivers manually.
echo.
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Installer" /v AlwaysInstallElevated /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Installer" /v SafeForScripting /t REG_DWORD /d 0 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Attachments" /v SaveZoneInformation /t REG_DWORD /d 2 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Edge" /v PdfSecureMode /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\Policies\Explorer" /v NoDriveTypeAutoRun /t REG_DWORD /d 0xFF /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\Policies\Explorer" /v NoAutorun /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" /v NoAutoplayfornonVolume /t REG_DWORD /d 1 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v HideFileExt /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" /v Start_TrackProgs /t REG_DWORD /d 0 /f
call :reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer" /v NoPreviewPane /t REG_DWORD /d 1 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Internet Explorer\Main" /v NotifyDisableIEOptions /t REG_DWORD /d 2 /f
call :reg add "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" /v ExcludeWUDriversInQualityUpdate /t REG_DWORD /d 1 /f
call :log "SECTION 14 explorer/misc" 0

rem ===========================================================================
rem SECTION 15 - VERIFICATION + gpresult
rem ===========================================================================
echo.
echo ===========================================================================
echo [15] VERIFICATION
echo ===========================================================================
if /i "%RUN_MODE%"=="D" (
    echo  DRY-RUN: skipping live registry verification, gpupdate, and gpresult.
    goto :after_verify
)
echo  Reading back key values. Only failures print here; all results go to log.
echo.
>>"%LOGFILE%" echo [%TIME%] === VERIFICATION ===

call :verify "Lsa NoLMHash" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" "NoLMHash" "0x1"
call :verify "Lsa RunAsPPL" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" "RunAsPPL" "0x1"
call :verify "WDigest UseLogonCredential" "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest" "UseLogonCredential" "0x0"
call :verify "NTLM outbound setting" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" "RestrictSendingNTLMTraffic" "0x%NTLM_OUT_VAL%"
call :verify "NTLM incoming setting" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" "RestrictReceivingNTLMTraffic" "0x%NTLM_IN_VAL%"
call :verify "NTLM receive audit" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa\MSV1_0" "AuditReceivingNTLMTraffic" "0x2"
call :verify "UAC admin prompt" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "ConsentPromptBehaviorAdmin" "0x2"
call :verify "UAC secure desktop" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "PromptOnSecureDesktop" "0x1"
call :verify "MSA sign-in blocked" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "NoConnectedUser" "0x3"
call :verify "LocalAccountTokenFilterPolicy" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "LocalAccountTokenFilterPolicy" "0x0"
call :verify "LLMNR off" "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" "EnableMulticast" "0x0"
call :verify "mDNS off" "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" "EnableMDNS" "0x0"
call :verify "Clear pagefile" "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management" "ClearPageFileAtShutdown" "0x1"
call :verify "Crash dump setting" "HKLM\SYSTEM\CurrentControlSet\Control\CrashControl" "CrashDumpEnabled" "0x%CRASH_VAL%"
call :verify "Driver blocklist" "HKLM\SYSTEM\CurrentControlSet\Control\CI\Config" "VulnerableDriverBlocklistEnable" "0x1"
call :verify "Telemetry off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\DataCollection" "AllowTelemetry" "0x0"
call :verify "Consumer features off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\CloudContent" "DisableWindowsConsumerFeatures" "0x1"
call :verify "Web search off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" "DisableWebSearch" "0x1"
call :verify "Delivery Optimization off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeliveryOptimization" "DODownloadMode" "0x0"
call :verify "WER off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Error Reporting" "Disabled" "0x1"
call :verify "Advertising ID off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo" "DisabledByGroupPolicy" "0x1"
call :verify "Location off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\LocationAndSensors" "DisableLocation" "0x1"
call :verify "Lock screen notifications off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" "NoLockScreenNotifications" "0x1"
call :verify "Explorer web services off" "HKLM\SOFTWARE\Policies\Microsoft\Windows Explorer" "NoWebServices" "0x1"
call :verify "Recent docs history off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" "NoRecentDocsHistory" "0x1"
call :verify "Start recent docs tracking off" "HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" "Start_TrackDocs" "0x0"
call :verify "Suggestions 338388 off" "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338388Enabled" "0x0"
call :verify "Suggestions 338389 off" "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-338389Enabled" "0x0"
call :verify "Suggestions 310093 off" "HKCU\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager" "SubscribedContent-310093Enabled" "0x0"
call :verify "WPN registry off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\CurrentVersion\WPN" "DisableWpnRegistry" "0x1"
call :verify "SettingSync off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\SettingSync" "DisableSettingSync" "0x2"
call :verify "FindMyDevice off" "HKLM\SOFTWARE\Policies\Microsoft\FindMyDevice" "AllowFindMyDevice" "0x0"
call :verify "Input personalization off" "HKLM\SOFTWARE\Policies\Microsoft\InputPersonalization" "AllowInputPersonalization" "0x0"
call :verify "Recall off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "AllowRecallEnablement" "0x0"
call :verify "AI analysis off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsAI" "DisableAIDataAnalysis" "0x1"
call :verify "Game DVR off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\GameDVR" "AllowGameDVR" "0x0"
call :verify "Insider builds off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\PreviewBuilds" "AllowBuildPreview" "0x0"
call :verify "Start recs off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" "HideRecommendedSection" "0x1"
call :verify "Search highlights off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Windows Search" "EnableDynamicContentInWSB" "0x0"
call :verify "Phone Link off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" "EnableMmx" "0x0"
call :verify "Nearby Sharing off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\NearbyShare" "DisableNearbySharing" "0x1"
call :verify "Installer elevated off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Installer" "AlwaysInstallElevated" "0x0"
call :verify "Autorun off" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" "NoAutorun" "0x1"
call :verify "MOTW preserved" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Attachments" "SaveZoneInformation" "0x2"
call :verify "Edge PDF secure" "HKLM\SOFTWARE\Policies\Microsoft\Edge" "PdfSecureMode" "0x1"
call :verify "WU driver exclusion" "HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate" "ExcludeWUDriversInQualityUpdate" "0x1"
call :verify "WCN registrars off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\WCN\Registrars" "EnableRegistrars" "0x0"

if /i "%TLS_OK%"=="Y" (
    call :verify "TLS 1.0 server off" "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\TLS 1.0\Server" "Enabled" "0x0"
    call :verify "RC4 128 off" "HKLM\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Ciphers\RC4 128/128" "Enabled" "0x0"
)
if /i "%LEGACYNET%"=="Y" (
    call :verify "SMBv1 off" "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" "SMBv1" "0x0"
    call :verify "LmCompatibility 5" "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" "LmCompatibilityLevel" "0x5"
)
if /i "%SHADOW_STACK%"=="Y" call :verify "Kernel shadow stack on" "HKLM\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\KernelShadowStack" "Enabled" "0x1"
if "%VBS_ON%"=="1" call :verify "VBS on" "HKLM\SOFTWARE\Policies\Microsoft\Windows\DeviceGuard" "EnableVirtualizationBasedSecurity" "0x1"
if /i "%STRICT_EXEC%"=="Y" call :verify "HTA disabled" "HKLM\SOFTWARE\Policies\Microsoft\Internet Explorer\Restrictions" "DisableHTA" "0x1"
if /i "%RDP_OFF%"=="Y" call :verify "RDP off" "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Terminal Services" "fDenyTSConnections" "0x1"
if /i "%REMOTEMGMT%"=="Y" call :verify "RPC restricted" "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\Rpc" "RestrictRemoteClients" "0x1"
if /i "%USB_BLOCK%"=="Y" call :verify "USB execute blocked" "HKLM\SOFTWARE\Policies\Microsoft\Windows\RemovableStorageDevices\{53f5630d-b6bf-11d0-94f2-00a0c91efb8b}" "Deny_Execute" "0x1"
if /i "%DEVICE_HARD%"=="Y" call :verify "DMA enum blocked" "HKLM\SOFTWARE\Policies\Microsoft\Windows\Kernel DMA Protection" "DeviceEnumerationPolicy" "0x0"
if /i "%XBOX_OFF%"=="Y" call :verify "UPnP service off" "HKLM\SYSTEM\CurrentControlSet\Services\upnphost" "Start" "0x4"
if /i "%FOOTPRINT_SVC%"=="Y" call :verify "SysMain off" "HKLM\SYSTEM\CurrentControlSet\Services\SysMain" "Start" "0x4"
if /i "%FOOTPRINT_SVC%"=="Y" call :verify "WSearch off" "HKLM\SYSTEM\CurrentControlSet\Services\WSearch" "Start" "0x4"
if /i "%WSH_OFF%"=="Y" call :verify "WSH off" "HKLM\SOFTWARE\Microsoft\Windows Script Host\Settings" "Enabled" "0x0"
if /i "%ACC_POLICY%"=="Y" call :verify "Idle lock 15m" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" "InactivityTimeoutSecs" "0x384"
if /i "%APPPRIV%"=="Y" call :verify "Background apps off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" "LetAppsRunInBackground" "0x2"
if /i "%MIC_VAL%"=="Y" call :verify "Microphone denied" "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" "LetAppsAccessMicrophone" "0x2"
if /i "%CAM_VAL%"=="Y" call :verify "Camera denied" "HKLM\SOFTWARE\Policies\Microsoft\Windows\AppPrivacy" "LetAppsAccessCamera" "0x2"
if /i "%ONEDRIVE_OFF%"=="Y" call :verify "OneDrive sync off" "HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive" "DisableFileSyncNGSC" "0x1"
if /i "%BT_OFF%"=="Y" call :verify "Bluetooth service off" "HKLM\SYSTEM\CurrentControlSet\Services\bthserv" "Start" "0x4"
if /i "%SPOOLER_OFF%"=="Y" call :verify "Spooler off" "HKLM\SYSTEM\CurrentControlSet\Services\Spooler" "Start" "0x4"
if /i "%DOH_MODE%"=="Y" call :verify "DoH required" "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" "EnableAutoDoh" "0x3"
if /i "%DOH_MODE%"=="O" call :verify "DoH opportunistic" "HKLM\SYSTEM\CurrentControlSet\Services\Dnscache\Parameters" "EnableAutoDoh" "0x2"
if "%DOMAINED%"=="1" if /i "%DOMAIN_OK%"=="Y" (
    call :verify "Kerberos AES-only" "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System\Kerberos\Parameters" "SupportedEncryptionTypes" "0x18"
)

echo.
echo  Verification failures: %VFAILS%
>>"%LOGFILE%" echo [%TIME%] VERIFICATION failures=%VFAILS%
echo  Refreshing policy and exporting GP result to %BK%\gpresult.html ...
gpupdate.exe /force >nul 2>&1
gpresult.exe /h "%BK%\gpresult.html" /f >nul 2>&1
call :log "gpupdate + gpresult" %errorlevel%
:after_verify

rem ===========================================================================
rem SECTION 16 - FINISH / REBOOT
rem ===========================================================================
echo.
echo ===========================================================================
echo [16] FINISH
echo ===========================================================================
if /i "%RUN_MODE%"=="D" (
    echo  Dry-run complete. No system changes were made.
    pause
    exit /b 0
)
if /i not "%RUN_MODE%"=="R" call :save_choices
echo  Hardening complete.
echo  Log file        : %LOGFILE%
echo  Rollback dir    : %BK%
echo  GP result       : %BK%\gpresult.html
echo  Failed steps    : %FAILS%
echo  Verify failures : %VFAILS%
echo  Rollback tip    : run this script and select Mode R = Revert, or import .reg files from %BK%
echo ===========================================================================
>>"%LOGFILE%" echo === Finished. Failures=%FAILS% VerifyFailures=%VFAILS% ===

call :ask REBOOT_NOW "Reboot now to finish applying changes?" Y
if /i "%REBOOT_NOW%"=="Y" (
    shutdown.exe /r /t 10 /c "Reboot to finish hardening"
) else (
    echo Reboot later to finish applying changes.
    pause
)
exit /b 0

rem ===========================================================================
rem FULL LIST PREVIEW (BEFORE RUNNING AUTO)
rem ===========================================================================
:show_list
echo.
echo ===========================================================================
echo [FULL HARDENING LIST]
echo ===========================================================================
echo  TLS/SCHANNEL: 2048-bit DH/RSA min key length; disables weak ciphers
echo   (RC2, RC4, DES, Triple DES, NULL), MD5/SHA-1 hashes, SSL 2.0/3.0,
echo   TLS 1.0/1.1, DTLS 1.0, and insecure renegotiation; enables SCSV,
echo   .NET strong crypto/system TLS defaults, and DTLS 1.2 / TLS 1.3.
echo.
echo  SMB/NETBIOS/LEGACY NETWORK: Removes SMBv1 optional feature/driver and
echo   SMBv1 server setting; disables default admin shares and null sessions;
echo   sets LmCompatibilityLevel=5; blocks anonymous SAM/access; disables
echo   NetBIOS over TCP/IP; enforces SMB signing and disables SMB compression
echo   and insecure guest logon.
echo.
echo  DNS/NAME RESOLUTION: Configures DoH ^(Required/Opportunistic/Skip^),
echo   disables LLMNR, mDNS, and WPAD auto-detect, enables IPv6 privacy
echo   extensions, and optionally disables Teredo/ISATAP/6to4 tunnels.
echo.
echo  KERNEL/BOOT/MITIGATIONS: Optionally enables VBS + Credential Guard
echo   ^(recoverable or UEFI-locked^), Crash Dump mode, Kernel Shadow Stack,
echo   boot hardening ^(testsigning/debug off, DEP OptIn^), and Exploit Protection;
echo   enables driver blocklist and clears pagefile at shutdown.
echo.
echo  ACCOUNTS/LOGON/UAC/CREDENTIALS: Disables LM hash and WDigest caching,
echo   enables RunAsPPL, configures outbound/inbound NTLM restrictions and
echo   auditing, disables Guest, hardens UAC/CredUI/MSA sign-in, and optionally
echo   applies password/lockout + 15-min idle lock, disables Administrator, or
echo   clears autologon credentials.
echo.
echo  REMOTE ACCESS: Optionally disables RDP/Remote Assistance ^(with NLA and
echo   high encryption set inside that block^) and optionally disables WinRM
echo   Basic auth, Remote Registry, WebClient, RPC Locator, and hardens RPC.
echo.
echo  DEVICES/PRINTING/REMOVABLE MEDIA: Optionally disables Print Spooler;
echo   always disables Fax; optionally disables hibernation, blocks executables
echo   from removable storage, and applies Kernel DMA Protection blocking.
echo.
echo  WIRELESS/MEDIA/GAMING: Optionally disables Bluetooth service, Xbox
echo   services + UPnP/SSDP, and simultaneous network connections.
echo.
echo  SCRIPTING/OFFICE/LEGACY FEATURES: Optionally disables Windows Script Host,
echo   blocks .hta execution, blocks Office macros from the internet ^(All or
echo   Core apps^), and removes PowerShell v2 + legacy features/capabilities.
echo.
echo  PRIVACY/TELEMETRY/AI + FEATURE TOGGLES: Disables telemetry, feedback,
echo   consumer/Spotlight features, CEIP, DiagTrack autologger/services, web/
echo   Cortana search, Feeds, Delivery Optimization, WER, Ads, Location, lock
echo   screen notifications, clipboard sync/history, activity feed, Find My
echo   Device, input/ink telemetry, WCN, Copilot, Game DVR, Insider builds,
echo   Start recommendations, Phone Link, Nearby Sharing, Recall, and telemetry
echo   scheduled tasks; optionally disables SysMain/WSearch or clears Recent.
echo.
echo  APP PRIVACY PERMISSIONS: Optionally denies background apps and app
echo   permissions, disables OneDrive sync, and sets Microphone/Camera policy.
echo.
echo  AUDIT/LOGGING: Enables command-line auditing and security audit
echo   subcategories, sets Security/System log sizes, enables PowerShell
echo   script block logging and transcription to a locked folder, and sets
echo   execution policy to RemoteSigned.
echo.
echo  DOMAIN-ONLY HARDENING: If domain-joined, optionally enforces Kerberos
echo   AES-only, LDAP signing/channel binding, and CachedLogonsCount=1.
echo.
echo  EXPLORER/MISC + SUPPORTING INFRASTRUCTURE: Hardens MSI/MOTW/Edge PDF/
echo   Autorun/Autoplay/Explorer/WU driver exclusion; exports .reg backups,
echo   creates a System Restore point, saves choices.txt, verifies keys, runs
echo   gpupdate/gpresult, and logs everything.
echo ===========================================================================
set "RUN_AUTO_NOW="
call :ask RUN_AUTO_NOW "Run in AUTO mode (A) now with these settings?" Y
if /i "%RUN_AUTO_NOW%"=="Y" (
    set "RUN_MODE=A"
    >>"%LOGFILE%" echo [%TIME%] RUN_MODE switched to A from List preview
    goto :after_mode_menu
)
goto :mode_menu

rem ===========================================================================
rem REVERT MODE (choice-aware)
rem ===========================================================================
:revert_mode
echo.
echo ===========================================================================
echo [REVERT]
echo ===========================================================================
set "LATEST_BK="
for /f "delims=" %%D in ('dir /b /ad /o-d "%BASE%rollback-*" 2^>nul') do (
    if not defined LATEST_BK set "LATEST_BK=%BASE%%%D"
)
if defined LATEST_BK (
    echo  Latest rollback folder found: "%LATEST_BK%"
) else (
    echo  No rollback-* folder found automatically in "%BASE%".
)
set "REV_DIR="
set /p "REV_DIR=  Enter rollback folder path (Enter=latest): "
if not defined REV_DIR set "REV_DIR=%LATEST_BK%"

set "HAS_CHOICES=0"
if defined REV_DIR if exist "%REV_DIR%\choices.txt" (
    set "HAS_CHOICES=1"
    echo  Loading choices from "%REV_DIR%\choices.txt" ...
    for /f "usebackq tokens=1* delims==" %%A in ("%REV_DIR%\choices.txt") do (
        if not "%%~A"=="" set "REV_%%~A=%%~B"
    )
    >>"%LOGFILE%" echo [%TIME%] REVERT loaded choices.txt from %REV_DIR%
) else (
    echo  No choices.txt found - reverting all script-managed toggles/services.
    >>"%LOGFILE%" echo [%TIME%] REVERT no choices.txt found
)

if defined REV_DIR if exist "%REV_DIR%\*.reg" (
    echo  Importing backed-up .reg files from "%REV_DIR%" ...
    for %%R in ("%REV_DIR%\*.reg") do (
        reg import "%%~fR" >nul 2>&1
        if errorlevel 1 (
            echo   [WARN] Failed to import "%%~nxR"
            set /a FAILS+=1
        ) else (
            >>"%LOGFILE%" echo [%TIME%] REVERT imported %%~nxR
        )
    )
)

rem --- Always-applied Section 10 / 10b / 12 / 14 resets ---
echo  Re-enabling default telemetry/feature services and tasks...
for %%S in (DiagTrack dmwappushservice lfsvc RetailDemo MapsBroker) do (
    sc.exe query "%%S" >nul 2>&1
    if not errorlevel 1 sc.exe config "%%S" start= demand >nul 2>&1
)
powershell.exe -NoProfile -Command "Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services' -EA SilentlyContinue | Where-Object { $_.PSChildName -like 'cbdhsvc*' } | ForEach-Object { Set-ItemProperty -Path $_.PSPath -Name 'Start' -Value 3 -Type DWord -EA SilentlyContinue }" >nul 2>&1
for %%T in (
    "\Microsoft\Windows\Application Experience\Microsoft Compatibility Appraiser"
    "\Microsoft\Windows\Application Experience\ProgramDataUpdater"
    "\Microsoft\Windows\Application Experience\StartupAppTask"
    "\Microsoft\Windows\Customer Experience Improvement Program\Consolidator"
    "\Microsoft\Windows\Customer Experience Improvement Program\UsbCeip"
    "\Microsoft\Windows\Customer Experience Improvement Program\KernelCeipTask"
) do schtasks.exe /change /tn "%%~T" /enable >nul 2>&1

rem --- Choice-specific reverts ---
if "%HAS_CHOICES%"=="0" (
    set "REV_TUNNEL_OFF=Y"
    set "REV_BOOT_OK=Y"
    set "REV_EXP_MIT=Y"
    set "REV_RDP_OFF=Y"
    set "REV_REMOTEMGMT=Y"
    set "REV_SPOOLER_OFF=Y"
    set "REV_HIBER_OFF=Y"
    set "REV_BT_OFF=Y"
    set "REV_XBOX_OFF=Y"
    set "REV_FOOTPRINT_SVC=Y"
)

if /i "%REV_TUNNEL_OFF%"=="Y" (
    echo  [Choice] Restoring IPv6 transition interfaces...
    netsh.exe interface teredo set state default >nul 2>&1
    netsh.exe interface isatap set state default >nul 2>&1
    netsh.exe interface 6to4 set state default >nul 2>&1
)
if /i "%REV_BOOT_OK%"=="Y" (
    echo  [Choice] Restoring boot config flags...
    bcdedit.exe /deletevalue {current} testsigning >nul 2>&1
    bcdedit.exe /deletevalue {current} debug >nul 2>&1
    bcdedit.exe /set {current} nx OptOut >nul 2>&1
)
if /i "%REV_EXP_MIT%"=="Y" (
    echo  [Choice] Resetting system Exploit Protection mitigations to default...
    powershell.exe -NoProfile -Command "Set-ProcessMitigation -System -Disable DEP,SEHOP,CFG,BottomUp,HighEntropy,TerminateOnError -EA SilentlyContinue" >nul 2>&1
)
if /i "%REV_RDP_OFF%"=="Y" (
    echo  [Choice] Re-enabling Remote Desktop / Remote Assistance defaults...
    reg add "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server" /v fDenyTSConnections /t REG_DWORD /d 0 /f >nul 2>&1
)
if /i "%REV_REMOTEMGMT%"=="Y" (
    echo  [Choice] Re-enabling WinRM, Remote Registry, WebClient, RpcLocator...
    for %%S in (WinRM RemoteRegistry WebClient RpcLocator) do (
        sc.exe query "%%S" >nul 2>&1
        if not errorlevel 1 sc.exe config "%%S" start= demand >nul 2>&1
    )
)
if /i "%REV_SPOOLER_OFF%"=="Y" (
    echo  [Choice] Re-enabling Print Spooler...
    sc.exe config Spooler start= auto >nul 2>&1
    sc.exe start Spooler >nul 2>&1
)
if /i "%REV_HIBER_OFF%"=="Y" (
    echo  [Choice] Re-enabling hibernation...
    powercfg.exe /hibernate on >nul 2>&1
)
if /i "%REV_BT_OFF%"=="Y" (
    echo  [Choice] Re-enabling Bluetooth Support Service...
    sc.exe config bthserv start= demand >nul 2>&1
    sc.exe start bthserv >nul 2>&1
)
if /i "%REV_XBOX_OFF%"=="Y" (
    echo  [Choice] Re-enabling Xbox and UPnP/SSDP services...
    for %%S in (upnphost SSDPSRV XblAuthManager XblGameSave XboxNetApiSvc WMPNetworkSvc) do (
        sc.exe query "%%S" >nul 2>&1
        if not errorlevel 1 sc.exe config "%%S" start= demand >nul 2>&1
    )
)
if /i "%REV_FOOTPRINT_SVC%"=="Y" (
    echo  [Choice] Re-enabling SysMain and WSearch...
    for %%S in (SysMain WSearch) do (
        sc.exe query "%%S" >nul 2>&1
        if not errorlevel 1 sc.exe config "%%S" start= demand >nul 2>&1
    )
)

echo  Refreshing Group Policy...
gpupdate.exe /force >nul 2>&1
call :log "REVERT complete" %errorlevel%

echo.
echo  Revert complete. Log saved to: %LOGFILE%
echo  NOTE: UEFI-locked Credential Guard and removed Windows optional features
echo        or capabilities cannot be undone by registry/service reset alone.
call :ask REBOOT_NOW "Reboot now to finish reverting changes?" Y
if /i "%REBOOT_NOW%"=="Y" (
    shutdown.exe /r /t 10 /c "Reboot to finish reverting hardening"
) else (
    echo Reboot later to finish reverting changes.
    pause
)
exit /b 0

rem ===========================================================================
rem HELPERS
rem ===========================================================================
:ask
rem %1 = var name, %2 = prompt text, %3 = default Y/N
set "%~1="
if /i "%RUN_MODE%"=="A" (
    set "%1=%~3"
    call :norm %~1 "%~3" "Y N" 0
    exit /b 0
)
if /i "%RUN_MODE%"=="D" (
    set "%1=%~3"
    call :norm %~1 "%~3" "Y N" 0
    exit /b 0
)
set /p "%~1=  %~2 [Y/N] (Enter=%~3): "
call :norm %~1 "%~3" "Y N" 1
exit /b 0

:ask3
rem %1 = var name, %2 = prompt text, %3 = default, %4 = allowed tokens
set "%~1="
if /i "%RUN_MODE%"=="A" (
    set "%1=%~3"
    call :norm %~1 "%~3" "%~4" 0
    exit /b 0
)
if /i "%RUN_MODE%"=="D" (
    set "%1=%~3"
    call :norm %~1 "%~3" "%~4" 0
    exit /b 0
)
set /p "%~1=  %~2: "
call :norm %~1 "%~3" "%~4" 1
exit /b 0

:norm
rem %1 = var name, %2 = default value, %3 = allowed list, %4 = warn on invalid (1/0)
call set "_v=%%%1%%"
set "_raw=%_v%"
if not defined _v set "_v=%~2"
set "_c=%_v:~0,1%"
set "_out="
for %%X in (%~3) do if /i "%_c%"=="%%X" set "_out=%%X"
if not defined _out (
    set "_out=%~2"
    if "%~4"=="1" if defined _raw echo   Invalid input "%_raw%" - using default "%~2".
)
set "%1=%_out%"
if /i not "%RUN_MODE%"=="D" >>"%LOGFILE%" echo [%TIME%] INPUT %~1 = %_out%
exit /b 0

:log
if /i "%RUN_MODE%"=="D" exit /b 0
>>"%LOGFILE%" echo [%TIME%] %~1 - rc=%~2
if not "%~2"=="0" set /a FAILS+=1
exit /b 0

:reg
if /i "%RUN_MODE%"=="D" (
    echo  [DRY-RUN] reg %*
    exit /b 0
)
reg %* >nul 2>&1
if errorlevel 1 (
    set /a FAILS+=1
    >>"%LOGFILE%" echo [%TIME%] FAIL reg %*
)
exit /b 0

:cmd
if /i "%RUN_MODE%"=="D" (
    echo  [DRY-RUN] %*
    exit /b 0
)
%* >nul 2>&1
set "_rc=%errorlevel%"
if not "%_rc%"=="0" (
    set /a FAILS+=1
    >>"%LOGFILE%" echo [%TIME%] FAIL cmd %* ^(rc=%_rc%^)
)
exit /b 0

:svc_off
if /i "%RUN_MODE%"=="D" (
    echo  [DRY-RUN] stop and disable service %~1
    exit /b 0
)
sc.exe stop "%~1" >nul 2>&1
sc.exe config "%~1" start= disabled >nul 2>&1
set "_rc=%errorlevel%"
if not "%_rc%"=="0" (
    set /a FAILS+=1
    >>"%LOGFILE%" echo [%TIME%] FAIL svc_off %~1 ^(rc=%_rc%^)
)
exit /b 0

:ps
if /i "%RUN_MODE%"=="D" (
    echo  [DRY-RUN] PS: %~2
    exit /b 0
)
powershell.exe -NoProfile -Command %1 >>"%LOGFILE%" 2>&1
set "_rc=%errorlevel%"
if not "%_rc%"=="0" (
    set /a FAILS+=1
    >>"%LOGFILE%" echo [%TIME%] FAIL ps %~2 ^(rc=%_rc%^)
)
exit /b 0

:verify
rem %1 = label, %2 = key, %3 = value name, %4 = expected data
set "VD="
for /f "tokens=2,3" %%A in ('reg query "%~2" /v "%~3" 2^>nul') do (
    if /i "%%A"=="REG_DWORD" set "VD=%%B"
    if /i "%%A"=="REG_SZ" set "VD=%%B"
    if /i "%%A"=="REG_EXPAND_SZ" set "VD=%%B"
)
set "VS=FAIL"
if /i "%VD%"=="%~4" set "VS=PASS"
if /i "%VS%"=="PASS" (
    >>"%LOGFILE%" echo [%TIME%] VERIFY PASS %~1
) else (
    set /a VFAILS+=1
    echo  [FAIL] %~1  ^(got "%VD%", want "%~4"^)
    >>"%LOGFILE%" echo [%TIME%] VERIFY FAIL %~1 got=%VD% want=%~4
)
exit /b 0

:export
set "K=%~1"
set "F=%K:\=_%"
set "F=%F::=_%"
reg query "%K%" >nul 2>&1
if errorlevel 1 (
    >>"%LOGFILE%" echo [%TIME%] export %K% - SKIP ^(key not present^)
    exit /b 0
)
reg export "%K%" "%BK%\%F%.reg" /y >nul 2>&1
set "RC=%errorlevel%"
>>"%LOGFILE%" echo [%TIME%] export %K% - rc=%RC%
if not "%RC%"=="0" set /a FAILS+=1
exit /b 0

:save_choices
if not exist "%BK%" exit /b 0
set "CFILE=%BK%\choices.txt"
> "%CFILE%" (
    for %%V in (
        TLS_OK LEGACYNET DOH_MODE TUNNEL_OFF VBS_MODE CRASH_MODE SHADOW_STACK
        BOOT_OK EXP_MIT NTLM_OUT NTLM_IN ACC_POLICY ADMIN_OFF AUTOLOGON
        RDP_OFF REMOTEMGMT SPOOLER_OFF HIBER_OFF USB_BLOCK DEVICE_HARD
        BT_OFF XBOX_OFF MINCONN WSH_OFF STRICT_EXEC OFFICE_MACRO MACRO_SCOPE
        LEGACY_FEAT FOOTPRINT_SVC CLEAR_MRU APPPRIV ONEDRIVE_OFF MIC_VAL
        CAM_VAL LOG_SIZE CLEAR_PSHIST DOMAIN_OK
    ) do call echo %%V=%%%V%%
)
>>"%LOGFILE%" echo [%TIME%] Saved choices manifest to %CFILE%
exit /b 0
