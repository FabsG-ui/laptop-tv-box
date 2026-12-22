# Keeps the TV box working. Runs every 2 minutes as SYSTEM, so no window ever shows on the TV.
#  - Sign-in screen on the TV but the TV account is signed in in the background: puts it back on screen.
#  - Phone remote not answering: restarts it.
#  - The PC got a new network address: redraws the QR code (only then).
Add-Type -Namespace W -Name S -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint WTSGetActiveConsoleSessionId();'
$data = "$env:ProgramData\LaptopTVBox"
$cfg = try { Get-Content "$data\config.json" -Raw | ConvertFrom-Json } catch { $null }
$port = if ($cfg -and $cfg.port) { [int]$cfg.port } else { 8765 }
$tvUser = if ($cfg -and $cfg.tvAccount) { [string]$cfg.tvAccount } else { '' }
$log = "$data\watchdog.log"
function Log($m) { if ((Test-Path $log) -and (Get-Item $log).Length -gt 1MB) { Move-Item $log "$log.old" -Force }; Add-Content $log "$(Get-Date -Format s) $m" }

$owners = @{}
Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | ForEach-Object { $o = Invoke-CimMethod -InputObject $_ -MethodName GetOwner; if ($o.User) { $owners[[int]$_.SessionId] = $o.User } }
$active = [int][W.S]::WTSGetActiveConsoleSessionId()
$user = $owners[$active]
if (-not $user) {
  $tv = $owners.Keys | Where-Object { $tvUser -and $owners[$_] -eq $tvUser } | Select-Object -First 1
  if ($null -ne $tv) { & tscon.exe $tv /dest:console; Log "TV account was off screen; put it back on the TV" }
  exit
}
$task = "Laptop TV Box - remote ($user)"
if (-not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue)) { exit }   # this account doesn't use the TV box

$ok = $false
foreach ($t in 4, 6) { try { Invoke-WebRequest "http://127.0.0.1:$port/ping" -Method Post -TimeoutSec $t -UseBasicParsing | Out-Null; $ok = $true; break } catch {} }
if (-not $ok) {
  # A stuck copy in another account can hold the port, so stop every copy, then start the one for the account on screen.
  Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" | Where-Object { $_.CommandLine -like '*LaptopTVBox\server.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
  Stop-ScheduledTask $task -ErrorAction SilentlyContinue; Start-Sleep -Seconds 1; Start-ScheduledTask $task
  Log "restarted remote for $user"
}

$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
$ip = if ($route) { (Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress }
$old = try { (Get-Content "$data\qr-ip.txt" -Raw).Trim() } catch { '' }
$qr = "Laptop TV Box - QR ($user)"
if ($ip -and $old -and $old -ne "http://${ip}:$port" -and (Get-ScheduledTask -TaskName $qr -ErrorAction SilentlyContinue)) { Start-ScheduledTask $qr; Log "address changed to $ip; redrawing QR" }
