<#
  Laptop TV Box installer. Run from an elevated PowerShell (or use LaptopTVBox-Setup.exe).
  Turns this Windows PC into a TV streaming box with a phone remote (scan the QR code on the TV).

  Examples:
    .\install.ps1                         # remote for the account that is signed in
    .\install.ps1 -TvAccount TV -Kiosk    # also a separate "TV" account, locked to the browser
    .\install.ps1 -All                    # everything below
    .\install.ps1 -Disable keyboard,saved # leave out remote features (see -Disable below)

  Every change is recorded in %ProgramData%\LaptopTVBox\install-state.json so uninstall.ps1 can undo it.
  A log is written to %ProgramData%\LaptopTVBox\install.log. Exit code 0 = success, 1 = failed.
#>
param(
  [string]$InstallDir = "$env:ProgramFiles\LaptopTVBox",
  [int]$Port = 8765,
  [string]$TvAccount,            # create a separate account for the TV (no password)
  [switch]$Kiosk,                # lock the TV account to the browser (Windows 10/11 Pro, Enterprise or Education)
  [switch]$AutoSignIn,           # the TV account signs in by itself when the PC starts
  [switch]$InstallBrave,         # install Brave if it's missing
  [switch]$BravePolicies,        # no sign-in/sync/password saving, pop-ups blocked, ad blocker, no history
  [switch]$TunePower,            # never sleep, screen always on, lid does nothing, no lock screen after wake
  [switch]$NoUpdateRestarts,     # Windows Update won't restart while someone is signed in
  [switch]$All,
  # Remote features to leave out. Everything is on by default.
  #   help      the Help button with one-tap fixes      continue   "Continue watching"
  #   search    "Where can I watch it?"                  saved      saving sites from the phone
  #   keyboard  typing on the TV from the phone          touchpad   touchpad and scroll bar
  #   display   "Show picture on TV / Both / Laptop"     volumeCap  Louder stops at 80%
  #   nightly   closing the browser at night to free memory
  #   pointer   hiding the mouse arrow on the TV when it isn't moving
  [string[]]$Disable = @()
)
$ErrorActionPreference = 'Stop'
$data = Join-Path $env:ProgramData 'LaptopTVBox'
New-Item -ItemType Directory $data -Force | Out-Null
Start-Transcript "$data\install.log" -Force | Out-Null
function Step($m) { Write-Host "-> $m" -ForegroundColor Cyan }
function Fail($m) { Write-Host "SETUP FAILED: $m" -ForegroundColor Red; Write-Host "Details: $data\install.log"; Stop-Transcript | Out-Null; exit 1 }

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Fail 'Please run this from PowerShell opened with "Run as administrator".' }
# "-Disable a,b" arrives as one string when run with -File (as Setup.exe does), so split it here
$Disable = @($Disable | ForEach-Object { $_ -split '[,\s]+' } | Where-Object { $_ })
$known = 'help','continue','search','saved','keyboard','touchpad','display','volumeCap','nightly','pointer','dimLaptop'
$bad = $Disable | Where-Object { $_ -notin $known }
if ($bad) { Fail "Unknown feature: $($bad -join ', '). Choose from: $($known -join ', ')" }
if ($All) { if (-not $TvAccount) { $TvAccount = 'TV' }; $Kiosk = $AutoSignIn = $InstallBrave = $BravePolicies = $TunePower = $NoUpdateRestarts = $true }
if ($TvAccount -and $TvAccount -notmatch '^[A-Za-z0-9_-]{1,20}$') { Fail "The TV account name '$TvAccount' should be letters and numbers only." }

# The person who uses this PC: the account signed in on screen, even when someone else typed the admin password.
$me = (Get-CimInstance Win32_ComputerSystem).UserName
if (-not $me) { $me = "$env:USERDOMAIN\$env:USERNAME" }
$meShort = $me.Split('\')[-1]
$src = Join-Path $PSScriptRoot 'src'
$state = [ordered]@{ version = 2; installDir = $InstallDir; port = $Port; tvAccount = $null; createdAccount = $false; kiosk = $false
                     autoSignIn = $false; bravePolicies = $false; power = $false; updatePolicy = $false }
$braveExe = "$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe"

try {
  Step "Copying files to $InstallDir"
  New-Item -ItemType Directory $InstallDir -Force | Out-Null
  Copy-Item "$src\*" $InstallDir -Recurse -Force
  icacls $data /grant '*S-1-5-32-545:(OI)(CI)M' | Out-Null     # every account can save sites and redraw the QR
  if (-not (Test-Path "$data\config.json")) {
    $cfg = Get-Content "$src\config.example.json" -Raw | ConvertFrom-Json
    $cfg.port = $Port; $cfg.tvAccount = $(if ($TvAccount) { $TvAccount } else { $meShort })
    $cfg | ConvertTo-Json -Depth 5 | Set-Content "$data\config.json" -Encoding UTF8
  }
  # Feature choices are applied on every run, so running setup again can switch them on or off
  $cfg = Get-Content "$data\config.json" -Raw | ConvertFrom-Json
  $feat = [ordered]@{}; foreach ($n in 'help','continue','search','saved','keyboard','touchpad','display','volumeCap','dimLaptop') { $feat[$n] = $n -notin $Disable }
  $cfg | Add-Member -NotePropertyName features -NotePropertyValue $feat -Force
  $cfg | Add-Member -NotePropertyName hidePointer -NotePropertyValue ('pointer' -notin $Disable) -Force
  $cfg | ConvertTo-Json -Depth 5 | Set-Content "$data\config.json" -Encoding UTF8
  if ($Disable) { Write-Host "   Left out: $($Disable -join ', ')" }
  if (-not (Test-Path "$data\saved.json")) { Set-Content "$data\saved.json" '[]' -Encoding ASCII }

  if ($InstallBrave -and -not (Test-Path $braveExe)) {
    Step 'Installing Brave'
    if (Get-Command winget -ErrorAction SilentlyContinue) {
      winget install --id Brave.Brave -e --scope machine --accept-package-agreements --accept-source-agreements --silent | Out-Host
    } else {
      $setup = "$env:TEMP\BraveBrowserSetup.exe"
      Invoke-WebRequest 'https://laptop-updates.brave.com/latest/winx64' -OutFile $setup -UseBasicParsing
      $sig = Get-AuthenticodeSignature $setup
      if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch 'Brave Software') { Remove-Item $setup -Force; throw 'The Brave download could not be verified.' }
      Start-Process $setup -ArgumentList '--system-level','--silent' -Wait; Remove-Item $setup -Force
    }
  }
  if (-not (Test-Path $braveExe) -and -not (Test-Path "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe")) {
    throw 'Brave is not installed. Install it from brave.com (or tick "Install Brave"), then run setup again.'
  }

  Step 'Letting the phone reach this PC on the home network only'
  netsh http delete urlacl url="http://+:$Port/" 2>$null | Out-Null
  netsh http add urlacl url="http://+:$Port/" sddl="D:(A;;GX;;;WD)" | Out-Null
  Get-NetFirewallRule -DisplayName 'Laptop TV Box remote' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
  New-NetFirewallRule -DisplayName 'Laptop TV Box remote' -Direction Inbound -Protocol TCP -LocalPort $Port -RemoteAddress LocalSubnet -Profile Private, Domain -Action Allow | Out-Null
  $pub = Get-NetConnectionProfile -ErrorAction SilentlyContinue | Where-Object NetworkCategory -eq 'Public'
  if ($pub) { Write-Host "   Note: '$($pub[0].Name)' is set as a public network. The phone can only connect once it is set to Private (Settings > Network > Wi-Fi > this network > Private)." -ForegroundColor Yellow }

  if ($BravePolicies) {
    Step 'Brave: no sign-in, pop-ups blocked, ad blocker on, no history'
    $k = 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave'; New-Item $k -Force | Out-Null
    $dw = @{ BrowserSignin = 0; SyncDisabled = 1; PasswordManagerEnabled = 0; BraveRewardsDisabled = 1; BraveWalletDisabled = 1; BraveVPNDisabled = 1; BraveAIChatEnabled = 0
             HardwareAccelerationModeEnabled = 1; BackgroundModeEnabled = 0; PromotionsEnabled = 0; MetricsReportingEnabled = 0; DefaultNotificationsSetting = 2
             DefaultPopupsSetting = 2; DefaultGeolocationSetting = 2; AutofillAddressEnabled = 0; AutofillCreditCardEnabled = 0; SavingBrowserHistoryDisabled = 1; HighEfficiencyModeEnabled = 1 }
    foreach ($n in $dw.Keys) { New-ItemProperty $k -Name $n -Value $dw[$n] -PropertyType DWord -Force | Out-Null }
    New-Item "$k\ExtensionInstallForcelist" -Force | Out-Null
    New-ItemProperty "$k\ExtensionInstallForcelist" -Name 1 -Value 'ddkjiahejlhfcafbddmgiahcphecmpfh;https://clients2.google.com/service/update2/crx' -PropertyType String -Force | Out-Null   # uBlock Origin Lite
    $state.bravePolicies = $true
  }

  if ($TunePower) {
    Step 'Power: never sleep, lid does nothing, no lock screen after wake'
    foreach ($s in 'standby-timeout','monitor-timeout','hibernate-timeout') { powercfg /change "$s-ac" 0; powercfg /change "$s-dc" 0 }
    powercfg -attributes SUB_BUTTONS 5ca83367-6e45-459f-a27b-476b1d01c936 -ATTRIB_HIDE
    powercfg /setacvalueindex SCHEME_CURRENT SUB_BUTTONS LIDACTION 0
    powercfg /setacvalueindex SCHEME_CURRENT SUB_NONE CONSOLELOCK 0; powercfg /setdcvalueindex SCHEME_CURRENT SUB_NONE CONSOLELOCK 0
    powercfg /setactive SCHEME_CURRENT
    $state.power = $true
  }

  if ($NoUpdateRestarts) {
    Step 'Windows Update: no automatic restarts while signed in'
    $wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'; New-Item "$wu\AU" -Force | Out-Null
    Set-ItemProperty "$wu\AU" NoAutoRebootWithLoggedOnUsers 1 -Type DWord
    $state.updatePolicy = $true
  }

  $accounts = @($me)
  if ($TvAccount) {
    if (-not (Get-LocalUser $TvAccount -ErrorAction SilentlyContinue)) {
      Step "Creating the '$TvAccount' account (no password)"
      New-LocalUser $TvAccount -NoPassword -FullName 'TV' -Description 'Laptop TV Box' | Out-Null
      Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $TvAccount
      Set-LocalUser $TvAccount -PasswordNeverExpires $true -UserMayChangePassword $false
      $state.createdAccount = $true
    }
    $state.tvAccount = $TvAccount; $accounts += "$env:COMPUTERNAME\$TvAccount"
    if ($AutoSignIn) {
      Step "The '$TvAccount' account signs in by itself at start-up"
      $w = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
      $state.autoSignIn = [ordered]@{ AutoAdminLogon = (Get-ItemProperty $w).AutoAdminLogon; DefaultUserName = (Get-ItemProperty $w).DefaultUserName; DefaultDomainName = (Get-ItemProperty $w).DefaultDomainName }
      Set-ItemProperty $w AutoAdminLogon '1'; Set-ItemProperty $w DefaultUserName $TvAccount; Set-ItemProperty $w DefaultDomainName $env:COMPUTERNAME
      Set-ItemProperty $w DefaultPassword ''
    }
  }

  Step 'Scheduled tasks: remote, watchdog, QR code, nightly refresh'
  $ps = { param($file, $extra) New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$InstallDir\$file`" $extra" }
  $forever = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero) -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
  $short = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 3) -MultipleInstances IgnoreNew
  $tvSide = if ($TvAccount) { @("$env:COMPUTERNAME\$TvAccount") } else { @() }   # desktop changes only ever happen in a TV account
  foreach ($acct in $accounts) {
    $who = $acct.Split('\')[-1]
    $p = New-ScheduledTaskPrincipal -UserId $acct -LogonType Interactive -RunLevel Limited
    Register-ScheduledTask -TaskName "Laptop TV Box - remote ($who)" -Action (& $ps 'server.ps1') -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $acct) -Principal $p -Settings $forever -Force | Out-Null
    if ($acct -in $tvSide) {
      Register-ScheduledTask -TaskName "Laptop TV Box - sign-in setup ($who)" -Action (& $ps 'tv-logon.ps1') -Trigger (New-ScheduledTaskTrigger -AtLogOn -User $acct) -Principal $p -Settings $short -Force | Out-Null
      Register-ScheduledTask -TaskName "Laptop TV Box - QR ($who)" -Action (& $ps 'update-qr.ps1') -Trigger (New-ScheduledTaskTrigger -Daily -At '23:59') -Principal $p -Settings $short -Force | Out-Null
      if ('nightly' -notin $Disable) { Register-ScheduledTask -TaskName "Laptop TV Box - nightly refresh ($who)" -Action (& $ps 'nightly.ps1') -Trigger (New-ScheduledTaskTrigger -Daily -At 5am) -Principal $p -Settings $short -Force | Out-Null }
    }
  }
  # One invisible watchdog for the whole PC
  Register-ScheduledTask -TaskName 'Laptop TV Box - watchdog' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$InstallDir\watchdog.ps1`"") `
    -Trigger (New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 2)) `
    -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest) -Settings $short -Force | Out-Null

  if ($Kiosk -and $TvAccount) {
    $edition = (Get-CimInstance Win32_OperatingSystem).Caption
    if ($edition -match 'Home') { Write-Host "   Skipping kiosk mode: $edition doesn't support it." -ForegroundColor Yellow }
    else {
      Step "Locking '$TvAccount' to the browser (kiosk mode)"
      $braveForKiosk = if (Test-Path $braveExe) { $braveExe } else { "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe" }
      $xml = @"
<?xml version="1.0" encoding="utf-8" ?>
<AssignedAccessConfiguration xmlns="http://schemas.microsoft.com/AssignedAccess/2017/config" xmlns:rs5="http://schemas.microsoft.com/AssignedAccess/201810/config">
  <Profiles><Profile Id="{7a5f1c2e-4b8d-4c6e-9f3a-2d1e0b7c9a44}">
    <AllAppsList><AllowedApps>
      <App DesktopAppPath="$braveForKiosk" rs5:AutoLaunch="false" />
      <App DesktopAppPath="%windir%\System32\WindowsPowerShell\v1.0\powershell.exe" />
      <App DesktopAppPath="%windir%\System32\DisplaySwitch.exe" />
    </AllowedApps></AllAppsList>
    <Taskbar ShowTaskbar="false" />
  </Profile></Profiles>
  <Configs><Config><Account>$env:COMPUTERNAME\$TvAccount</Account><DefaultProfile Id="{7a5f1c2e-4b8d-4c6e-9f3a-2d1e0b7c9a44}" /></Config></Configs>
</AssignedAccessConfiguration>
"@
      # The kiosk setting can only be written by SYSTEM: run it once through a temporary task (kept in Program Files, not user-writable).
      $tmp = "$InstallDir\kiosk-apply.ps1"; Remove-Item "$data\kiosk.log" -ErrorAction SilentlyContinue
      @"
try { `$o = Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_AssignedAccess'; `$o.Configuration = [System.Security.SecurityElement]::Escape(@'
$xml
'@); Set-CimInstance -CimInstance `$o; 'OK' | Out-File '$data\kiosk.log' } catch { "ERROR `$(`$_.Exception.Message)" | Out-File '$data\kiosk.log' }
"@ | Set-Content $tmp -Encoding UTF8
      Register-ScheduledTask -TaskName 'Laptop TV Box - kiosk (one time)' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$tmp`"") -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest) -Force | Out-Null
      Start-ScheduledTask 'Laptop TV Box - kiosk (one time)'
      foreach ($i in 1..60) { if (Test-Path "$data\kiosk.log") { break }; Start-Sleep -Seconds 1 }
      Unregister-ScheduledTask 'Laptop TV Box - kiosk (one time)' -Confirm:$false; Remove-Item $tmp -Force
      $k = Get-Content "$data\kiosk.log" -ErrorAction SilentlyContinue
      if ($k -match '^OK') { $state.kiosk = $true; Write-Host '   kiosk: on' } else { Write-Host "   Kiosk mode could not be turned on ($k). Everything else works." -ForegroundColor Yellow }
    }
  }

  $state | ConvertTo-Json -Depth 5 | Set-Content "$data\install-state.json" -Encoding UTF8

  Step 'Starting the remote now'
  Start-ScheduledTask "Laptop TV Box - remote ($meShort)"
  Start-Sleep -Seconds 5
  $ok = $false; foreach ($i in 1..10) { try { Invoke-WebRequest "http://127.0.0.1:$Port/ping" -Method Post -TimeoutSec 3 -UseBasicParsing | Out-Null; $ok = $true; break } catch { Start-Sleep -Seconds 2 } }
  if (-not $ok) { throw 'The remote did not start. See the log for details.' }
} catch { Fail $_.Exception.Message }

$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
$ip = if ($route) { (Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress }
$url = "http://${ip}:$Port"
Write-Host ""
Write-Host "Done. On your phone (same Wi-Fi) open $url and add it to the home screen." -ForegroundColor Green
Write-Host "Print the one-page guide for the TV: open $url/cheatsheet in a browser and print it."
Write-Host "Tip: reserve this PC's address in your router (DHCP reservation) so the phone icon keeps working."
Stop-Transcript | Out-Null
exit 0
