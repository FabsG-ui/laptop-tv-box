# Nightly Brave refresh (05:00): closes Brave only if nobody has used the remote for 3 hours, so it never cuts off a film.
Add-Type -Namespace W -Name S -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint WTSGetActiveConsoleSessionId();'
$me = (Get-Process -Id $PID).SessionId
$last = Get-Date 0; try { $last = [datetime]::Parse((Get-Content "$env:ProgramData\LaptopTVBox\lastuse.txt" -Raw).Trim()) } catch {}
if (((Get-Date) - $last).TotalHours -lt 3) { Add-Content "$env:ProgramData\LaptopTVBox\nightly.log" "$(Get-Date -Format s) skipped, remote used at $last"; exit }
$b = Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $me }
if (-not $b) { exit }
# Something still playing (a long film)? Leave it alone.
try { Add-Type -Path "$PSScriptRoot\audio.cs"; $peak = 0; foreach ($i in 1..5) { $peak = [Math]::Max($peak, [TVAudio.Sound]::Peak()); Start-Sleep -Milliseconds 400 }
  if ($peak -gt 0.001) { Add-Content "$env:ProgramData\LaptopTVBox\nightly.log" "$(Get-Date -Format s) skipped, sound is playing"; exit } } catch {}
$b | Where-Object { $_.MainWindowHandle -ne 0 } | ForEach-Object { $_.CloseMainWindow() | Out-Null }
Start-Sleep -Seconds 5
Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $me } | Stop-Process -Force
Add-Content "$env:ProgramData\LaptopTVBox\nightly.log" "$(Get-Date -Format s) closed Brave to free memory"
