# Starts Brave fresh on the TV start page: forgets the previous session's tabs and skips the "restore pages?" prompt.
param([switch]$Fullscreen, [string]$Url = 'http://localhost:8765/start')
$ErrorActionPreference = 'SilentlyContinue'
$brave = @("$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe", "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1

$me = (Get-Process -Id $PID).SessionId
if (-not (Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $me })) {
  $data = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"
  Get-ChildItem $data -Directory | Where-Object { $_.Name -eq 'Default' -or $_.Name -like 'Profile *' } | ForEach-Object {
    Remove-Item "$($_.FullName)\Sessions" -Recurse -Force
    Remove-Item "$($_.FullName)\Current Session","$($_.FullName)\Current Tabs","$($_.FullName)\Last Session","$($_.FullName)\Last Tabs" -Force
    $pref = "$($_.FullName)\Preferences"
    if (Test-Path $pref) {
      $t = [IO.File]::ReadAllText($pref)
      $t = $t -replace '"exit_type":"[^"]*"', '"exit_type":"Normal"' -replace '"exited_cleanly":false', '"exited_cleanly":true'
      [IO.File]::WriteAllText($pref, $t)
    }
  }
}

$argList = @('--no-first-run','--no-default-browser-check','--hide-crash-restore-bubble','--disable-session-crashed-bubble', $(if ($Fullscreen) { '--start-fullscreen' } else { '--start-maximized' }), $Url)
Start-Process $brave -ArgumentList $argList



