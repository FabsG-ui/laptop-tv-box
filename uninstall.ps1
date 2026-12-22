<# Removes Laptop TV Box. Run from an elevated PowerShell. Your personal files and Brave itself are left alone.
   -RemoveTvAccount   also deletes the TV account (only if the installer created it) and its profile folder.
   -KeepProgramFiles  leaves the program folder (the .exe uninstaller removes it itself). #>
param([switch]$RemoveTvAccount, [switch]$KeepProgramFiles)
$ErrorActionPreference = 'Continue'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Host 'Please run this from PowerShell opened with "Run as administrator".' -ForegroundColor Yellow; exit 1 }
$data = Join-Path $env:ProgramData 'LaptopTVBox'
$state = if (Test-Path "$data\install-state.json") { Get-Content "$data\install-state.json" -Raw | ConvertFrom-Json } else { $null }
$dir = if ($state) { $state.installDir } else { "$env:ProgramFiles\LaptopTVBox" }
$port = if ($state) { $state.port } else { 8765 }

Write-Host '-> Stopping and removing scheduled tasks'
Get-ScheduledTask | Where-Object TaskName -like 'Laptop TV Box*' | ForEach-Object { Stop-ScheduledTask -TaskName $_.TaskName -ErrorAction SilentlyContinue; Unregister-ScheduledTask -TaskName $_.TaskName -Confirm:$false }
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*LaptopTVBox*' -and $_.ProcessId -ne $PID } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

Write-Host '-> Removing the network rule'
netsh http delete urlacl url="http://+:$port/" | Out-Null
Get-NetFirewallRule -DisplayName 'Laptop TV Box remote' -ErrorAction SilentlyContinue | Remove-NetFirewallRule

if ($state -and $state.kiosk) {
  Write-Host '-> Turning kiosk mode off'
  $tmp = "$dir\kiosk-off.ps1"
  "`$o = Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_AssignedAccess'; `$o.Configuration = `$null; Set-CimInstance -CimInstance `$o; 'OK' | Out-File '$data\kiosk-off.log'" | Set-Content $tmp
  Register-ScheduledTask -TaskName 'LTVB kiosk off' -Action (New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$tmp`"") -Principal (New-ScheduledTaskPrincipal -UserId 'SYSTEM' -RunLevel Highest) -Force | Out-Null
  Start-ScheduledTask 'LTVB kiosk off'; foreach ($i in 1..60) { if (Test-Path "$data\kiosk-off.log") { break }; Start-Sleep -Seconds 1 }
  Unregister-ScheduledTask 'LTVB kiosk off' -Confirm:$false; Remove-Item $tmp -Force
}
if ($state -and $state.autoSignIn) {
  Write-Host '-> Turning automatic sign-in off'
  $w = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
  Set-ItemProperty $w AutoAdminLogon $(if ($state.autoSignIn.AutoAdminLogon) { $state.autoSignIn.AutoAdminLogon } else { '0' })
  if ($state.autoSignIn.DefaultUserName) { Set-ItemProperty $w DefaultUserName $state.autoSignIn.DefaultUserName }
  Remove-ItemProperty $w -Name DefaultPassword -ErrorAction SilentlyContinue
}
if ($state -and $state.bravePolicies) { Write-Host '-> Removing Brave policies'; Remove-Item 'HKLM:\SOFTWARE\Policies\BraveSoftware\Brave' -Recurse -Force }
if ($state -and $state.updatePolicy) { Remove-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU' -Name NoAutoRebootWithLoggedOnUsers -ErrorAction SilentlyContinue }
if ($RemoveTvAccount -and $state -and $state.createdAccount -and $state.tvAccount) {
  Write-Host "-> Deleting the '$($state.tvAccount)' account"
  $sid = (Get-LocalUser $state.tvAccount).SID.Value
  Remove-LocalUser $state.tvAccount
  Get-CimInstance Win32_UserProfile | Where-Object SID -eq $sid | Remove-CimInstance
}
# The remote may have hidden the mouse pointer; bring the normal pointers back
Add-Type -Namespace LTVB -Name P -MemberDefinition '[DllImport("user32.dll")] public static extern bool SystemParametersInfo(uint a, uint b, System.IntPtr c, uint d);'
[LTVB.P]::SystemParametersInfo(0x57, 0, [IntPtr]::Zero, 0) | Out-Null
Write-Host '-> Removing program files'
if (-not $KeepProgramFiles) { Remove-Item $dir -Recurse -Force }
Remove-Item $data -Recurse -Force
Write-Host 'Done. (Power settings were left as they are.)' -ForegroundColor Green
