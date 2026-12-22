# Keeps the QR code on the TV pointing at this PC's current address. Redraws it only when the address changed.
param([switch]$Force)
$port = 8765; try { $c = Get-Content "$env:ProgramData\LaptopTVBox\config.json" -Raw | ConvertFrom-Json; if ($c.port) { $port = [int]$c.port } } catch {}
$dir = "$env:ProgramData\LaptopTVBox"; $png = "$dir\remote-qr.png"; $stamp = "$dir\qr-ip.txt"
$route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Sort-Object RouteMetric | Select-Object -First 1
if (-not $route) { exit }
$ip = (Get-NetIPAddress -InterfaceIndex $route.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress
if (-not $ip) { exit }
$url = "http://${ip}:$port"
$old = if (Test-Path $stamp) { (Get-Content $stamp -Raw).Trim() } else { '' }
if (-not $Force -and $old -eq $url -and (Test-Path $png)) { exit }
$browser = @('C:\Program Files\Google\Chrome\Application\chrome.exe', 'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe', 'C:\Program Files\Microsoft\Edge\Application\msedge.exe') | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $browser) { exit }
$tmp = "$env:TEMP\tvqr-$PID.png"; $prof = "$env:TEMP\tvqr-profile"
$page = 'file:///' + ($PSScriptRoot -replace '\\','/') + '/wallpaper.html?u=' + [uri]::EscapeDataString($url)
& $browser --headless --disable-gpu --hide-scrollbars "--user-data-dir=$prof" --window-size=1920,1080 --virtual-time-budget=4000 "--screenshot=$tmp" $page 2>$null | Out-Null
foreach ($i in 1..40) { if ((Test-Path $tmp) -and (Get-Item $tmp).Length -gt 5000) { Start-Sleep -Milliseconds 500; break }; Start-Sleep -Milliseconds 500 }   # the browser returns before the file is written
if (-not (Test-Path $tmp) -or (Get-Item $tmp).Length -lt 5000) { exit }
Move-Item $tmp $png -Force; Set-Content $stamp $url
Add-Type -Namespace TVQ -Name W -MemberDefinition '[DllImport("user32.dll",CharSet=CharSet.Unicode)] public static extern bool SystemParametersInfo(int a,int b,string c,int d);'
[TVQ.W]::SystemParametersInfo(0x14, 0, $png, 3) | Out-Null
Add-Content "$dir\qr.log" "$(Get-Date -Format s) QR now points to $url"
