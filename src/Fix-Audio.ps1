# Dell Chromebook 3100 (Fleex) - One-Click Audio Fix v2.1, 24 Dec 2026
# One-click fix pack built by Omotoso Omotayo Olawande - github.com/ola1de
# Driver: ferrellsl/Chromebook-SOF-Audio 0.6.6 (open source, unmodified .sys files)
#
# Modes: Install | Finish (auto after restart) | Verify (auto after restart)
#        Uninstall | Diagnose
# Exit codes: 0 done, 10 restart-to-finish, 11 restart-to-verify,
#             20 blocked Secure Boot, 21 blocked hardware, 22 blocked Windows build,
#             30 failed (see log on Desktop)
param(
    [string]$Mode = "Install",
    [string]$ExePath = "",
    [string]$PayloadDir = ""
)

$ErrorActionPreference = "Continue"
if (-not $PayloadDir) { $PayloadDir = Join-Path $PSScriptRoot "payload" }
if (-not $ExePath) { $ExePath = Join-Path $PSScriptRoot "Dell3100-Audio-Fix.exe" }

# v2.0 bug (seen on the Dell 24 Dec 2026): the 32-bit installer launched
# 32-bit PowerShell, where pnputil does not exist and forcing a 64-bit driver
# fails with 0xE0000235 (ERROR_IN_WOW64). Relaunch in 64-bit PowerShell.
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $ps64 = Join-Path $env:SystemRoot "Sysnative\WindowsPowerShell\v1.0\powershell.exe"
    if (Test-Path $ps64) {
        Write-Host "Restarting this fix in 64-bit PowerShell (32-bit cannot install 64-bit drivers)..."
        & $ps64 -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -Mode $Mode -ExePath $ExePath -PayloadDir $PayloadDir
        exit $LASTEXITCODE
    }
}
# Full paths for system tools (never rely on PATH, which was also broken).
$script:SysDir = Join-Path $env:SystemRoot "System32"
$sysnativeDir = Join-Path $env:SystemRoot "Sysnative"
if (Test-Path (Join-Path $sysnativeDir "pnputil.exe")) { $script:SysDir = $sysnativeDir }
$script:PnpUtil = Join-Path $script:SysDir "pnputil.exe"
$script:BcdEdit = Join-Path $script:SysDir "bcdedit.exe"

$script:LogDir = Join-Path $env:ProgramData "Dell3100AudioFix"
New-Item -ItemType Directory -Path $script:LogDir -Force | Out-Null
$script:LogFile = Join-Path $script:LogDir "fix-log.txt"
$script:Desktop = [Environment]::GetFolderPath("Desktop")
if (-not $script:Desktop) { $script:Desktop = Join-Path $env:USERPROFILE "Desktop" }
$script:DesktopLog = Join-Path $script:Desktop "Dell3100-Audio-Fix-Log.txt"

function Log($msg) {
    $line = "[{0}] {1}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $msg
    Write-Host $msg
    Add-Content -Path $script:LogFile -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue
}
function LogBlank { Log "" }
function Copy-LogToDesktop {
    try { Copy-Item $script:LogFile $script:DesktopLog -Force -ErrorAction Stop } catch { }
}
function Pause-End($msg) {
    LogBlank
    Log $msg
    Log "Full log saved to your Desktop: Dell3100-Audio-Fix-Log.txt"
    Log "Built by Omotoso Omotayo Olawande - github.com/ola1de"
    Log "For Coffee (BTC): bc1qylg5s8eta989ltn6ggyvrqfk0ptjztv3h5q3ty"
    Copy-LogToDesktop
    try { Read-Host "Press Enter to close this window" | Out-Null } catch { }
}
function Ask-Restart($why) {
    LogBlank
    Log $why
    Log "After the restart this fix will open again by itself to finish. Click Yes if Windows asks for permission."
    Log "If nothing opens after the restart, just run Dell3100-Audio-Fix.exe again - it will continue from where it stopped."
    Copy-LogToDesktop
    $a = ""
    try { $a = Read-Host "Restart now? Type Y and press Enter (anything else = restart later yourself)" } catch { }
    if ($a -match "^[Yy]") {
        Log "Restarting now..."
        Copy-LogToDesktop
        Restart-Computer -Force
        Start-Sleep -Seconds 30
    } else {
        Log "OK - restart the Chromebook yourself when ready, then let the fix finish."
        try { Read-Host "Press Enter to close this window" | Out-Null } catch { }
    }
}

# ---------- device helpers ----------
function Get-Dev($pattern) {
    Get-PnpDevice -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -like $pattern } | Select-Object -First 1
}
function Get-DevProp($instanceId, $key) {
    try {
        $p = Get-PnpDeviceProperty -InstanceId $instanceId -KeyName $key -ErrorAction Stop
        return $p.Data
    } catch { return $null }
}
function Get-SignedDriver($instanceId) {
    Get-CimInstance Win32_PnPSignedDriver -ErrorAction SilentlyContinue |
        Where-Object { $_.DeviceID -eq $instanceId } | Select-Object -First 1
}
function Describe-Dev($label, $pattern) {
    $d = Get-Dev $pattern
    if (-not $d) { Log ("{0}: NOT FOUND ({1})" -f $label, $pattern); return $null }
    $prob = Get-DevProp $d.InstanceId "DEVPKEY_Device_ProblemCode"
    $sd = Get-SignedDriver $d.InstanceId
    $drv = "no driver"
    if ($sd) { $drv = "{0} {1} signed by {2}" -f $sd.InfName, $sd.DriverVersion, $sd.Signer }
    Log ("{0}: {1} | status {2} | problem code {3} | {4} | {5}" -f $label, $d.FriendlyName, $d.Status, $prob, $drv, $d.InstanceId)
    return $d
}

# Force a driver onto a device (what devcon update does). Needed because a
# properly signed Intel/CoolStar driver outranks this test-signed one, so a
# plain pnputil /add-driver /install silently keeps the old driver - the main
# reason the old pack could install "successfully" and still give no sound.
$script:NewDevSrc = @"
using System;
using System.Runtime.InteropServices;
public static class DellAudioNewDev {
    [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern bool UpdateDriverForPlugAndPlayDevicesW(IntPtr hwnd, string hardwareId,
        string fullInfPath, uint installFlags, out bool rebootRequired);
    public static int Update(string hardwareId, string inf, out bool reboot) {
        if (UpdateDriverForPlugAndPlayDevicesW(IntPtr.Zero, hardwareId, inf, 1, out reboot))
            return 0;
        int e = Marshal.GetLastWin32Error();
        return e == 0 ? -1 : e;
    }
}
"@
function Force-Driver($infPath, $hardwareId, $label) {
    if (-not ("DellAudioNewDev" -as [type])) {
        try { Add-Type -TypeDefinition $script:NewDevSrc -ErrorAction Stop }
        catch { Log ("{0}: could not load driver-update helper: {1}" -f $label, $_.Exception.Message); return $false }
    }
    $reboot = $false
    $err = [DellAudioNewDev]::Update($hardwareId, $infPath, [ref]$reboot)
    if ($err -eq 0) {
        Log ("{0}: driver forced on OK (reboot flagged: {1})" -f $label, $reboot)
        return $true
    }
    Log ("{0}: forcing driver FAILED, Windows error 0x{1:X8}" -f $label, $err)
    if (('0x{0:X8}' -f $err) -eq '0xE0000235') {
        Log "That error means a 32-bit process tried to install a 64-bit driver. Run the v2.1 exe, which launches 64-bit PowerShell."
    }
    return $false
}
function Force-DriverForDevice($pattern, $infPath, $label, $fallbackHwId) {
    $d = Get-Dev $pattern
    $hwId = $fallbackHwId
    if ($d) {
        $ids = Get-DevProp $d.InstanceId "DEVPKEY_Device_HardwareIds"
        if ($ids) {
            $infText = ""
            try { $infText = Get-Content $infPath -Raw -ErrorAction Stop } catch { }
            foreach ($id in $ids) {
                if ($infText -and $infText.ToUpper().Contains($id.ToUpper())) { $hwId = $id; break }
            }
        }
    }
    Log ("{0}: installing {1} for hardware ID {2}" -f $label, (Split-Path $infPath -Leaf), $hwId)
    return (Force-Driver $infPath $hwId $label)
}
function Stage-Package($infPath, $label) {
    $out = & $script:PnpUtil /add-driver $infPath 2>&1 | Out-String
    $code = $LASTEXITCODE
    Log ("{0}: staged in driver store (pnputil exit {1})" -f $label, $code)
    if ($code -ne 0 -and $out) { Log $out.Trim() }
}
function Remove-OtherPackages($originalName, $keepPublished) {
    if (-not $keepPublished) {
        Log ("Keeping other {0} packages (could not confirm which one is in use)." -f $originalName)
        return
    }
    $out = & $script:PnpUtil /enum-drivers 2>&1 | Out-String
    $rx = [regex]("Published Name:\s+(oem\d+\.inf)\s+Original Name:\s+" + [regex]::Escape($originalName))
    foreach ($m in $rx.Matches($out)) {
        $pub = $m.Groups[1].Value
        if ($pub -ieq $keepPublished) { continue }
        & $script:PnpUtil /delete-driver $pub /force 2>&1 | Out-Null
        Log ("Removed old {0} package {1} so Windows cannot fall back to it." -f $originalName, $pub)
    }
}
function Scan-Devices {
    & $script:PnpUtil /scan-devices 2>&1 | Out-Null
}

# ---------- system state helpers ----------
function Test-SecureBootOn {
    try { return [bool](Confirm-SecureBootUEFI -ErrorAction Stop) } catch { }
    try {
        $v = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\SecureBoot\State" -ErrorAction Stop
        return ($v.UEFISecureBootEnabled -eq 1)
    } catch { return $false }
}
function Test-TestSigningOn {
    $bcd = & $script:BcdEdit /enum "{current}" 2>$null | Out-String
    return ($bcd -match "testsigning\s+Yes")
}
function Test-HvciRunning {
    try {
        $dg = Get-CimInstance -Namespace "root\Microsoft\Windows\DeviceGuard" -ClassName Win32_DeviceGuard -ErrorAction Stop
        if ($dg.SecurityServicesRunning -contains 2) { return $true }
    } catch { }
    try {
        $k = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
        $v = Get-ItemProperty $k -ErrorAction Stop
        return ($v.Enabled -eq 1)
    } catch { return $false }
}
function Add-TestCertificate {
    # Some Windows installs have no TrustedPublisher store key and then
    # Import-Certificate fails with "Access denied" even as administrator
    # (upstream issue #12, the old pack's code-1 failure). Create missing keys.
    $cer = Join-Path $PayloadDir "cbsof-test.cer"
    foreach ($store in "Root", "TrustedPublisher") {
        $key = "HKLM:\SOFTWARE\Microsoft\SystemCertificates\$store"
        if (-not (Test-Path $key)) {
            New-Item -Path $key -Force | Out-Null
            Log ("Created missing $store certificate store key (this was the old pack's code-1 failure).")
        }
        Import-Certificate -FilePath $cer -CertStoreLocation "Cert:\LocalMachine\$store" | Out-Null
    }
    Log "Test certificate trusted (Root + TrustedPublisher)."
}
function Clear-CrashGuard {
    Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Enum\CSAUDIO" -ErrorAction SilentlyContinue |
        Where-Object { $_.PSChildName -like "ADSP*" } | Get-ChildItem -ErrorAction SilentlyContinue |
        ForEach-Object {
            Remove-ItemProperty -Path (Join-Path $_.PSPath "Device Parameters") -Name CbsofPowerUpPending -ErrorAction SilentlyContinue
        }
    Log "Crash guard cleared (so the DSP is allowed to try again)."
}
function Set-AudioServices {
    foreach ($svc in "AudioEndpointBuilder", "Audiosrv") {
        try { Set-Service $svc -StartupType Automatic -ErrorAction Stop } catch { }
    }
    Log "Windows Audio services set to Automatic."
}
function Restart-AudioServices {
    Set-AudioServices
    foreach ($svc in "AudioEndpointBuilder", "Audiosrv") {
        try { Restart-Service $svc -Force -ErrorAction Stop; Log ("Service {0} restarted." -f $svc) }
        catch {
            try { Start-Service $svc -ErrorAction Stop; Log ("Service {0} started." -f $svc) }
            catch { Log ("Service {0} could not be started: {1}" -f $svc, $_.Exception.Message) }
        }
    }
}
function Set-RunOnce($arg) {
    $key = "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce"
    if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
    $val = '"{0}" {1}' -f $ExePath, $arg
    Set-ItemProperty -Path $key -Name "Dell3100AudioFix" -Value $val
    Log ("Set to continue automatically after restart ({0})." -f $arg)
}
function Clear-RunOnce {
    Remove-ItemProperty -Path "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce" -Name "Dell3100AudioFix" -ErrorAction SilentlyContinue
}
function Get-Endpoints {
    Get-PnpDevice -Class AudioEndpoint -ErrorAction SilentlyContinue
}
function Test-SpeakerEndpoint {
    $eps = Get-Endpoints
    foreach ($e in $eps) {
        if ($e.FriendlyName -match "Chromebook SOF" -and $e.Status -eq "OK") { return $e }
    }
    return $null
}
function Play-TestTone {
    try {
        $w = New-Object -ComObject WScript.Shell
        1..3 | ForEach-Object { $w.SendKeys([string][char]175) }
    } catch { }
    Start-Sleep -Milliseconds 500
    try {
        $ding = Join-Path $env:SystemRoot "Media\ding.wav"
        if (Test-Path $ding) {
            (New-Object System.Media.SoundPlayer $ding).PlaySync()
            Log "Played the Windows test tone. You should have heard a ding from the speakers."
            return
        }
    } catch { Log ("Test tone could not play: {0}" -f $_.Exception.Message) }
    try { [Console]::Beep(880, 400) } catch { }
}

function Confirm-ClockForCert {
    # The test certificate is only valid 15 Nov 2026 - 15 Nov 2036. The Dell's
    # clock read 27 May 2025 on 24 Dec 2026, which makes Windows reject the
    # driver signature. Try a time resync first, then set the build date.
    try {
        $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 (Join-Path $PayloadDir "cbsof-test.cer")
    } catch { Log "Could not read the test certificate dates; continuing."; return }
    $now = Get-Date
    Log ("System date/time: {0} | driver certificate valid {1} to {2}" -f $now, $cert.NotBefore, $cert.NotAfter)
    if ($now -ge $cert.NotBefore -and $now -le $cert.NotAfter) { return }
    Log "WARNING: this Chromebook's clock is outside the driver certificate's validity, so Windows would reject the driver. Fixing the clock..."
    try {
        Set-Service w32time -StartupType Automatic -ErrorAction SilentlyContinue
        Start-Service w32time -ErrorAction SilentlyContinue
        & (Join-Path $script:SysDir "w32tm.exe") /resync /force 2>&1 | Out-Null
        Start-Sleep -Seconds 3
    } catch { }
    $now = Get-Date
    if ($now -ge $cert.NotBefore -and $now -le $cert.NotAfter) {
        Log ("Clock corrected by time sync: {0}" -f $now)
        return
    }
    try {
        $target = Get-Date ("2026-12-24 " + $now.ToString("HH:mm:ss"))
        Set-Date -Date $target | Out-Null
        Log ("Clock set to {0} (this fix's build date) so the driver certificate is valid. Turn on automatic date/time in Settings afterwards to get the exact time." -f (Get-Date))
    } catch {
        Log ("Could not set the clock: {0}. Set the correct date in Settings > Time and language, then run this fix again." -f $_.Exception.Message)
    }
}

function Write-Diagnostics {
    LogBlank
    Log "----- DIAGNOSTICS (send the Desktop log file to Muse if sound still fails) -----"
    try {
        $os = Get-CimInstance Win32_OperatingSystem
        Log ("Windows: {0} build {1} ({2})" -f $os.Caption, $os.BuildNumber, $os.OSArchitecture)
        $cs = Get-CimInstance Win32_ComputerSystem
        Log ("Machine: {0} {1}" -f $cs.Manufacturer, $cs.Model)
    } catch { }
    Log ("System date/time: {0} | 64-bit process: {1}" -f (Get-Date), [Environment]::Is64BitProcess)
    Log ("Secure Boot ON: {0} | Test signing ON: {1} | Memory Integrity (HVCI) running: {2}" -f (Test-SecureBootOn), (Test-TestSigningOn), (Test-HvciRunning))
    try {
        $sac = Get-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy" -ErrorAction Stop
        Log ("Smart App Control state: {0} (1 = on, can block test-signed drivers)" -f $sac.VerifiedAndReputablePolicyState)
    } catch { Log "Smart App Control state: not reported" }
    foreach ($svc in "AudioEndpointBuilder", "Audiosrv") {
        try { $s = Get-Service $svc; Log ("Service {0}: {1}, start type {2}" -f $svc, $s.Status, $s.StartType) } catch { }
    }
    Describe-Dev "Audio DSP (PCI)" "PCI\VEN_8086&DEV_3198*" | Out-Null
    Describe-Dev "DSP child (CSAUDIO)" "CSAUDIO\ADSP*" | Out-Null
    Describe-Dev "DA7219 headset codec" "ACPI\DLGS7219*" | Out-Null
    Describe-Dev "MAX98357A speaker amp" "ACPI\MX98357A*" | Out-Null
    Log "Audio endpoints:"
    $eps = Get-Endpoints
    if ($eps) { foreach ($e in $eps) { Log ("  {0} | {1} | {2}" -f $e.Status, $e.FriendlyName, $e.InstanceId) } }
    else { Log "  (none - Windows sees no speakers/headphones at all)" }
    Log "Media devices:"
    $media = Get-PnpDevice -Class Media -ErrorAction SilentlyContinue
    if ($media) { foreach ($m in $media) { Log ("  {0} | {1} | {2}" -f $m.Status, $m.FriendlyName, $m.InstanceId) } }
    else { Log "  (none)" }
    # cbsof's own log from the registry
    $keys = Get-ChildItem "HKLM:\SYSTEM\CurrentControlSet\Enum\CSAUDIO" -ErrorAction SilentlyContinue |
            Where-Object { $_.PSChildName -like "ADSP*" } | Get-ChildItem -ErrorAction SilentlyContinue
    foreach ($k in $keys) {
        $p = Get-ItemProperty (Join-Path $k.PSPath "Device Parameters") -ErrorAction SilentlyContinue
        if ($p.CbsofJack) { Log ("Jack status: {0}" -f $p.CbsofJack) }
        if ($p.CbsofLog) { Log "cbsof driver log:"; Log $p.CbsofLog }
        if ($p.CbsofLogPrevious) { Log "cbsof previous log:"; Log $p.CbsofLogPrevious }
    }
    Log "Driver store (audio packages):"
    $drv = & $script:PnpUtil /enum-drivers 2>&1 | Out-String
    foreach ($block in ($drv -split "`r?`n`r?`n")) {
        if ($block -match "cbsof|sklhdaudbus|da7219|max98357a|csaudio") { Log $block.Trim() }
    }
    Log "----- END DIAGNOSTICS -----"
}

# ---------- full forced install (test signing must already be active) ----------
function Invoke-FullInstall {
    LogBlank
    Log "Installing all four audio drivers, forcing each one on (old signed drivers cannot outrank them)..."
    Clear-CrashGuard
    $busInf   = Join-Path $PayloadDir "sklhdaudbus\sklhdaudbus.inf"
    $codecInf = Join-Path $PayloadDir "da7219\da7219.inf"
    $ampInf   = Join-Path $PayloadDir "max98357a\max98357a.inf"
    $dspInf   = Join-Path $PayloadDir "cbsof\cbsof.inf"
    Stage-Package $busInf "Bus driver"
    Stage-Package $codecInf "DA7219 codec driver"
    Stage-Package $ampInf "Speaker amp driver"
    Stage-Package $dspInf "SOF DSP driver"

    # 1. Bus driver on the PCI device. This creates the CSAUDIO DSP child.
    #    If Intel SST / old CoolStar bus is sitting there, this replaces it.
    $okBus = Force-DriverForDevice "PCI\VEN_8086&DEV_3198*" $busInf "Bus driver (CoolStar HD Audio 1.0.6.1)" "PCI\VEN_8086&DEV_3198&CC_0401"
    Scan-Devices
    $child = $null
    for ($i = 0; $i -lt 45; $i++) {
        $child = Get-Dev "CSAUDIO\ADSP*"
        if ($child) { break }
        Start-Sleep -Seconds 1
        if ($i -eq 15) { Scan-Devices }
    }
    if ($child) { Log ("DSP child device appeared: {0} ({1})" -f $child.FriendlyName, $child.InstanceId) }
    else { Log "DSP child device has not appeared yet - it should appear after the restart, and the verify step will finish the job." }

    # 2. Codec + amp
    $okCodec = Force-DriverForDevice "ACPI\DLGS7219*" $codecInf "DA7219 headset codec" "ACPI\DLGS7219"
    if (Get-Dev "ACPI\MX98357A*") {
        Force-DriverForDevice "ACPI\MX98357A*" $ampInf "MAX98357A speaker amp" "ACPI\MX98357A" | Out-Null
    } else {
        Log "MAX98357A speaker amp device not listed (its driver is staged; Windows will bind it when the device appears)."
    }

    # 3. SOF DSP driver on the child device
    $okDsp = $false
    if ($child) {
        $okDsp = Force-DriverForDevice "CSAUDIO\ADSP*" $dspInf "SOF DSP driver (cbsof)" "CSAUDIO\ADSP&CTLR_VEN_8086&CTLR_DEV_3198"
    }

    # 4. Remove rival packages so Windows cannot silently fall back
    Start-Sleep -Seconds 3
    $pairs = @(
        @("PCI\VEN_8086&DEV_3198*", "sklhdaudbus.inf"),
        @("ACPI\DLGS7219*", "da7219.inf"),
        @("ACPI\MX98357A*", "max98357a.inf"),
        @("CSAUDIO\ADSP*", "cbsof.inf")
    )
    foreach ($pair in $pairs) {
        $d = Get-Dev $pair[0]
        if ($d) {
            $sd = Get-SignedDriver $d.InstanceId
            if ($sd) { Remove-OtherPackages $pair[1] $sd.InfName }
        }
    }

    Scan-Devices
    Restart-AudioServices
    Start-Sleep -Seconds 5
    Describe-Dev "Audio DSP (PCI)" "PCI\VEN_8086&DEV_3198*" | Out-Null
    Describe-Dev "DSP child (CSAUDIO)" "CSAUDIO\ADSP*" | Out-Null
    $ep = Test-SpeakerEndpoint
    if ($ep) { Log ("Speaker endpoint found: {0}" -f $ep.FriendlyName) }
    else { Log "Speaker endpoint not present yet (normal before the restart)." }
    return ($okBus -and $okCodec -and ($okDsp -or -not $child))
}

# ---------- modes ----------
LogBlank
Log "============================================================"
Log ("Dell Chromebook 3100 Audio Fix v2.1 - mode: {0} - {1}" -f $Mode, (Get-Date -Format "yyyy-MM-dd HH:mm:ss"))
Log "Driver: Chromebook-SOF-Audio 0.6.6 (ferrellsl, open source, unmodified)"
Log "============================================================"

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Log "This fix must run as administrator. Right-click Dell3100-Audio-Fix.exe and choose Run as administrator."
    Pause-End "Stopped: not running as administrator. Nothing was changed."
    exit 30
}
Get-ChildItem $PayloadDir -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue

if ($Mode -eq "Diagnose") {
    Write-Diagnostics
    Pause-End "Diagnosis only - nothing was changed. Send the Desktop log file to Muse."
    exit 0
}

if ($Mode -eq "Uninstall") {
    Clear-RunOnce
    Log "Removing the free audio driver..."
    $child = Get-Dev "CSAUDIO\ADSP*"
    if ($child) { & $script:PnpUtil /disable-device $child.InstanceId 2>&1 | Out-Null }
    $out = & $script:PnpUtil /enum-drivers 2>&1 | Out-String
    foreach ($name in "cbsof.inf", "sklhdaudbus.inf", "da7219.inf", "max98357a.inf") {
        $rx = [regex]("Published Name:\s+(oem\d+\.inf)\s+Original Name:\s+" + [regex]::Escape($name))
        foreach ($m in $rx.Matches($out)) {
            & $script:PnpUtil /delete-driver $m.Groups[1].Value /force 2>&1 | Out-Null
            Log ("Removed {0} package {1}." -f $name, $m.Groups[1].Value)
        }
    }
    if ($child) { & $script:PnpUtil /enable-device $child.InstanceId 2>&1 | Out-Null }
    $thumb = "E7B9B63BC34E4FF08C16947ED048FD24D6F59DDF"
    Get-ChildItem Cert:\LocalMachine\Root, Cert:\LocalMachine\TrustedPublisher -ErrorAction SilentlyContinue |
        Where-Object { $_.Thumbprint -eq $thumb } | Remove-Item -ErrorAction SilentlyContinue
    Log "Test certificate removed."
    & $script:BcdEdit /set testsigning off 2>&1 | Out-Null
    Log "Test signing turned off (Test Mode watermark goes away after restart)."
    Write-Diagnostics
    Ask-Restart "Uninstall done. Restart to finish removing the driver."
    exit 10
}

if ($Mode -eq "Verify") {
    Clear-RunOnce
    Confirm-ClockForCert
    Log "Checking whether sound is working now..."
    Scan-Devices
    Start-Sleep -Seconds 5
    $ep = Test-SpeakerEndpoint
    if (-not $ep) {
        Log "No speaker endpoint yet - restarting the Windows Audio services and checking again..."
        Restart-AudioServices
        Scan-Devices
        Start-Sleep -Seconds 8
        $ep = Test-SpeakerEndpoint
    }
    if (-not $ep) {
        # DSP child may only have appeared after this restart: finish the swap now.
        $child = Get-Dev "CSAUDIO\ADSP*"
        $sd = $null
        if ($child) { $sd = Get-SignedDriver $child.InstanceId }
        if ($child -and (-not $sd -or $sd.InfName -notmatch "oem\d+\.inf" -or $child.Status -ne "OK")) {
            Log "DSP device needs the driver swap finished - doing it now..."
            Invoke-FullInstall | Out-Null
            Start-Sleep -Seconds 5
            $ep = Test-SpeakerEndpoint
        }
    }
    Write-Diagnostics
    if ($ep) {
        Play-TestTone
        Pause-End ("SUCCESS: '{0}' is present and working. Test speakers, headphone jack and microphone, then tell Muse the result." -f $ep.FriendlyName)
        exit 0
    }
    Pause-End "STILL NO SOUND: Windows still sees no Chromebook speaker endpoint. Do not reinstall repeatedly - send Muse the Desktop log file (Dell3100-Audio-Fix-Log.txt) or a photo of this window, and we will fix the exact cause it shows."
    exit 30
}

if ($Mode -eq "Finish") {
    Clear-RunOnce
    Log "Finishing the install now that Test Mode is active..."
    if (Test-SecureBootOn) {
        Write-Diagnostics
        Pause-End "BLOCKED: Secure Boot is ON, so Windows refuses this driver. Restart, press ESC at the rabbit/hare splash, open Device Manager > Secure Boot Configuration, untick Attempt Secure Boot, save, then run Dell3100-Audio-Fix.exe again. Nothing else was changed."
        exit 20
    }
    Confirm-ClockForCert
    Add-TestCertificate
    $ok = Invoke-FullInstall
    Write-Diagnostics
    Set-RunOnce "/verify"
    if ($ok) {
        Ask-Restart "Drivers installed. One more restart loads them cleanly, then the fix checks the speakers and plays a test tone by itself."
        exit 11
    }
    Ask-Restart "Driver install hit a problem (see log above). Restart once - the fix will check again by itself - and send Muse the Desktop log if sound still fails."
    exit 11
}

# ----- Install (first run, or re-run to continue) -----
Log "Step 1 of 3: checking this Chromebook..."
try {
    $build = [int](Get-CimInstance Win32_OperatingSystem).BuildNumber
} catch { $build = 0 }
Log ("Windows build: {0} (driver needs 19041 or later)" -f $build)
if ($build -gt 0 -and $build -lt 19041) {
    Write-Diagnostics
    Pause-End "BLOCKED: this Windows build is too old for the driver (needs Windows 10 version 2004 / build 19041 or Windows 11). Nothing was changed."
    exit 22
}
$dspPci = Describe-Dev "Audio DSP (PCI)" "PCI\VEN_8086&DEV_3198*"
$codec = Describe-Dev "DA7219 headset codec" "ACPI\DLGS7219*"
if (-not $dspPci -or -not $codec) {
    Write-Diagnostics
    Pause-End "BLOCKED: the Gemini Lake audio DSP (PCI 8086:3198) or DA7219 codec was not found, so this driver does not match this machine. Nothing was changed. Send Muse the Desktop log."
    exit 21
}
if (Test-SecureBootOn) {
    Write-Diagnostics
    Pause-End "BLOCKED: Secure Boot is ON, so Windows will refuse this driver. Restart, press ESC at the rabbit/hare splash, open Device Manager > Secure Boot Configuration, untick Attempt Secure Boot, save and exit, then run Dell3100-Audio-Fix.exe again. Nothing was changed."
    exit 20
}
Log "Hardware match confirmed: Gemini Lake DSP + DA7219 codec, Secure Boot off."

LogBlank
Log "Step 2 of 3: preparing Windows (restore point, certificate, Test Mode)..."
try {
    Enable-ComputerRestore -Drive "C:\" -ErrorAction SilentlyContinue
    Checkpoint-Computer -Description "Before Dell 3100 Audio Fix v2.1" -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
    Log "Restore point created."
} catch { Log "Restore point could not be created (continuing - nothing important is on this Windows)." }

Confirm-ClockForCert
Add-TestCertificate
$needRestart = $false
if (-not (Test-TestSigningOn)) {
    & $script:BcdEdit /set testsigning on 2>&1 | Out-Null
    Log "Test signing turned ON (takes effect after restart; you will see a Test Mode watermark - that is expected)."
    $needRestart = $true
} else {
    Log "Test signing is already ON."
}
if (Test-HvciRunning) {
    $k = "HKLM:\SYSTEM\CurrentControlSet\Control\DeviceGuard\Scenarios\HypervisorEnforcedCodeIntegrity"
    try {
        if (-not (Test-Path $k)) { New-Item -Path $k -Force | Out-Null }
        Set-ItemProperty -Path $k -Name "Enabled" -Value 0 -Type DWord
        Log "Memory Integrity (Core Isolation) was ON - it blocks test-signed drivers, so it is now set OFF (takes effect after restart). You can turn it back on in Windows Security after uninstalling this driver."
        $needRestart = $true
    } catch { Log ("Could not turn Memory Integrity off: {0}" -f $_.Exception.Message) }
} else {
    Log "Memory Integrity is off (good - it would block this driver)."
}
# Fast Startup can keep the old driver state across a "restart"
try {
    Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power" -Name "HiberbootEnabled" -Value 0 -Type DWord -ErrorAction Stop
    Log "Fast Startup turned off so the restart really reloads drivers."
} catch { }
Set-AudioServices
Clear-CrashGuard

# Stage every package now so the post-restart finish needs no files hunt
foreach ($pair in @(@("sklhdaudbus\sklhdaudbus.inf","Bus driver"), @("da7219\da7219.inf","DA7219 codec driver"), @("max98357a\max98357a.inf","Speaker amp driver"), @("cbsof\cbsof.inf","SOF DSP driver"))) {
    Stage-Package (Join-Path $PayloadDir $pair[0]) $pair[1]
}

if ($needRestart) {
    Set-RunOnce "/finish"
    Write-Diagnostics
    Ask-Restart "Step 3 of 3 happens by itself after the restart: the fix opens again, forces all four drivers on, restarts once more, then checks the speakers and plays a test tone."
    exit 10
}

LogBlank
Log "Step 3 of 3: Test Mode is already active, so installing everything now..."
$ok = Invoke-FullInstall
Write-Diagnostics
Set-RunOnce "/verify"
if ($ok) {
    Ask-Restart "Drivers installed. Restart once to load them cleanly - after that the fix checks the speakers and plays a test tone by itself."
    exit 11
}
Ask-Restart "Driver install hit a problem (see log above). Restart once - the fix will check by itself - and send Muse the Desktop log if sound still fails."
exit 11
