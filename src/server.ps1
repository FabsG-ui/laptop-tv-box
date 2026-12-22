# Laptop TV Box server: serves the phone remote on the home network and opens sites in Brave on this PC.
$ErrorActionPreference = 'Continue'
(Get-Process -Id $PID).PriorityClass = 'AboveNormal'   # stay responsive when a heavy site loads the CPU
$port  = 8765
$root  = $PSScriptRoot
$brave = @("C:\Program Files\BraveSoftware\Brave-Browser\Application\brave.exe","$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
$mySession = (Get-Process -Id $PID).SessionId
$homeUrl = "http://localhost:$port/start"

# Settings live in C:\ProgramData\LaptopTVBox\config.json (written by the installer). Only the sites listed there can be opened from the phone.
$data = Join-Path $env:ProgramData 'LaptopTVBox'
$cfgPath = @("$data\config.json", "$root\config.example.json") | Where-Object { Test-Path $_ } | Select-Object -First 1
$cfg = [IO.File]::ReadAllText($cfgPath) | ConvertFrom-Json
if ($cfg.port) { $port = [int]$cfg.port }
$sites = @{}; $siteList = @()
foreach ($s in $cfg.sites) { if ($s.id -and $s.url -match '^https?://') { $sites[[string]$s.id] = [string]$s.url; $siteList += [ordered]@{ id = [string]$s.id; name = [string]$s.name; note = [string]$s.note; group = [string]$s.group; url = [string]$s.url } } }
$sitesJson = ConvertTo-Json @($siteList) -Compress; if ($siteList.Count -eq 1) { $sitesJson = "[$sitesJson]" }; if (-not $siteList) { $sitesJson = '[]' }
$homeUrl = "http://localhost:$port/start"
$searchUrl = if ($cfg.searchUrl) { [string]$cfg.searchUrl } else { 'https://www.justwatch.com/us/search?q=' }
# Optional features (the installer's tick-boxes). Missing = on.
$features = [ordered]@{ help = $true; continue = $true; search = $true; saved = $true; keyboard = $true; touchpad = $true; display = $true; volumeCap = $true }
if ($cfg.features) { foreach ($p in $cfg.features.PSObject.Properties) { if ($features.Contains($p.Name)) { $features[$p.Name] = [bool]$p.Value } } }
$featuresJson = ConvertTo-Json $features -Compress

Add-Type -Namespace TV -Name Keys -MemberDefinition @'
[DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr extra);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
[DllImport("kernel32.dll")] public static extern uint WTSGetActiveConsoleSessionId();
public static bool IsFull(IntPtr h) { return (GetWindowLong(h, -16) & 0x00C00000) == 0; }
[DllImport("user32.dll")] public static extern void mouse_event(uint flags, int dx, int dy, int data, UIntPtr extra);
public static void Press(params byte[] vks) {
  foreach (var v in vks) keybd_event(v, 0, 0, UIntPtr.Zero);
  for (int i = vks.Length - 1; i >= 0; i--) keybd_event(vks[i], 0, 2, UIntPtr.Zero);
}
'@

Add-Type -AssemblyName System.Windows.Forms
try { Add-Type -Path "$root\audio.cs" } catch {}
# Opens the address in Brave's current tab, so the Back button returns to where you were.
function Open-InBrave($url) {
  $p = Get-BraveWin
  if (-not $p) { & "$root\start-brave.ps1" -Fullscreen -Url $url; return }
  [TV.Keys]::Press(0x87); [TV.Keys]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 200
  # The address bar can't be used in full screen: leave a full-screen video first (Esc), then the full-screen window (F11). Keep-Full brings it back.
  foreach ($k in 0x1B, 0x7A) {
    if (-not [TV.Keys]::IsFull($p.MainWindowHandle)) { break }
    [TV.Keys]::Press($k); foreach ($i in 1..8) { Start-Sleep -Milliseconds 80; if (-not [TV.Keys]::IsFull($p.MainWindowHandle)) { break } }
  }
  Start-Sleep -Milliseconds 150
  [System.Windows.Forms.SendKeys]::SendWait('^l'); Start-Sleep -Milliseconds 150
  $safe = [regex]::Replace($url, '[+^%~(){}\[\]]', '{$0}')
  # DELETE drops Brave's own suggestion, so "youtube.com" can't turn into an old video
  [System.Windows.Forms.SendKeys]::SendWait($safe + '{DELETE}'); [System.Windows.Forms.SendKeys]::SendWait('{ENTER}')
}
function Get-BraveWin {
  $p = Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 -and $_.SessionId -eq $mySession } | Select-Object -First 1
  if ($p -and -not $p.Responding) {   # frozen Brave: wait a moment, then restart it on the last site
    Start-Sleep -Milliseconds 1500; $p.Refresh()
    if (-not $p.Responding) { Restart-Brave; return $null }
  }
  $p
}
function Get-Last { try { [IO.File]::ReadAllText("$data\last.json") | ConvertFrom-Json } catch { $null } }
function Restart-Brave {
  Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $mySession } | Stop-Process -Force
  Start-Sleep -Seconds 1
  $l = Get-Last; if ($l -and $l.url) { & "$root\start-brave.ps1" -Fullscreen -Url $l.url } else { & "$root\start-brave.ps1" -Fullscreen }
}
function Set-Sound([int]$delta) {
  [TVAudio.Sound]::SetMute($false)
  $l = [TVAudio.Sound]::Level(); $v = $l + $delta; if ($delta -gt 0 -and $features.volumeCap) { $v = [Math]::Min([Math]::Max($l, 80), $v) }   # never past 80% by pressing Louder
  $v = [Math]::Max(0, [Math]::Min(100, $v)); [TVAudio.Sound]::SetLevel($v); "$v"
}

# Runs a navigation and puts Brave back in full screen if it was full screen before.
function Keep-Full([scriptblock]$action) {
  $p = Get-BraveWin; $was = $p -and [TV.Keys]::IsFull($p.MainWindowHandle)
  & $action
  if ($was) {
    $okRow = 0
    foreach ($i in 1..8) {
      Start-Sleep -Milliseconds 300
      $p = Get-BraveWin
      if ($p -and -not [TV.Keys]::IsFull($p.MainWindowHandle)) { [TV.Keys]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; [TV.Keys]::Press(0x7A); break }
      if (++$okRow -ge 2) { break }
    }
  }
}
function Focus-Brave {
  $p = Get-BraveWin
  if ($p) { [TV.Keys]::Press(0x87); [TV.Keys]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; Start-Sleep -Milliseconds 150 }
}

# Back / Skip 10 seconds. YouTube's arrow keys only jump 5 seconds, so press twice there.
function Skip-Video([byte]$key) {
  Focus-Brave; [TV.Keys]::Press($key)
  $p = Get-BraveWin; if ($p -and $p.MainWindowTitle -match 'YouTube [-–] Brave$') { Start-Sleep -Milliseconds 40; [TV.Keys]::Press($key) }
}

# Sites saved from the phone (shared by both accounts)
$savedFile = "$data\saved.json"
function Get-Saved {
  if (-not (Test-Path $savedFile)) { return }
  $x = [IO.File]::ReadAllText($savedFile) | ConvertFrom-Json   # a read error throws (500) instead of wiping the list
  foreach ($i in $x) { if ($i.id -and $i.url) { [pscustomobject]@{ id = [string]$i.id; name = [string]$i.name; url = [string]$i.url } } }
}
function Item-Json($i) { ConvertTo-Json ([ordered]@{ id = $i.id; name = $i.name; url = $i.url }) -Compress }
function List-Json($list) { '[' + ((@($list) | Where-Object { $_ } | ForEach-Object { Item-Json $_ }) -join ',') + ']' }
function Set-Saved($list) {
  $list = @($list | Select-Object -Last 60)
  $tmp = "$savedFile.tmp"; [IO.File]::WriteAllText($tmp, (List-Json $list), (New-Object Text.UTF8Encoding $false))
  Move-Item $tmp $savedFile -Force -ErrorAction Stop
}

Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
# Reads the address of the page Brave is showing, without touching the page if possible.
function Get-CurrentPage {
  $p = Get-BraveWin; if (-not $p) { return $null }
  $title = ($p.MainWindowTitle -replace ' [-–] Brave$', '').Trim()
  $url = $null
  try {
    $el = [Windows.Automation.AutomationElement]::FromHandle($p.MainWindowHandle)
    $cond = New-Object Windows.Automation.PropertyCondition([Windows.Automation.AutomationElement]::ControlTypeProperty, [Windows.Automation.ControlType]::Edit)
    $e = $el.FindFirst([Windows.Automation.TreeScope]::Descendants, $cond)
    if ($e) { $v = $e.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).Current.Value; if ($v -and $v -notmatch '\s') { $url = $v } }
  } catch {}
  if (-not $url -and -not [TV.Keys]::IsFull($p.MainWindowHandle)) {   # fallback (never while full screen): copy the address bar
    [System.Windows.Forms.Clipboard]::Clear()
    Focus-Brave; [System.Windows.Forms.SendKeys]::SendWait('^l'); Start-Sleep -Milliseconds 150
    [System.Windows.Forms.SendKeys]::SendWait('^c'); Start-Sleep -Milliseconds 150; [TV.Keys]::Press(0x1B); [TV.Keys]::Press(0x1B)
    $url = [System.Windows.Forms.Clipboard]::GetText()
  }
  if ($url -and $url -notmatch '^[a-z]+://') { $url = 'https://' + $url }
  if ($url -notmatch '^https?://') { return $null }
  [pscustomobject]@{ url = $url; title = $(if ($title) { $title } else { ([uri]$url).Host }) }
}

function Handle-Request($ctx) {
  $req = $ctx.Request; $res = $ctx.Response
  $status = 200; $body = 'ok'; $type = 'text/plain; charset=utf-8'; $script:afterKind = $null; $script:afterArg = $null
  try {
    $path = $req.Url.AbsolutePath
    # Only this home network may use the remote: right Host name, and POSTs must come from the remote page itself
    # (web pages on other sites can't add the X-TV header). The TV's own start page on this PC is allowed as is.
    $local = [Net.IPAddress]::IsLoopback($req.RemoteEndPoint.Address)
    $hostName = ($req.Url.Host).ToLower()
    $pc = [regex]::Escape($env:COMPUTERNAME.ToLower())
    if ($hostName -notmatch ('^(localhost|127\.0\.0\.1|' + $pc + '|' + $pc + '\.local|192\.168\.\d{1,3}\.\d{1,3}|10\.\d{1,3}\.\d{1,3}\.\d{1,3}|172\.(1[6-9]|2\d|3[01])\.\d{1,3}\.\d{1,3})$')) { $res.StatusCode = 403; $res.Close(); return }
    if ($req.HttpMethod -eq 'POST' -and -not $local -and $req.Headers['X-TV'] -ne '1') { $res.StatusCode = 403; $res.Close(); return }
    if ($req.HttpMethod -eq 'POST' -and $path -ne '/ping') { $script:lastUse = Get-Date }
    if ($path -eq '/ping') { $res.StatusCode = 200; $res.Close(); return }
    # Mouse and scroll that piled up while a slow action ran are dropped instead of replayed
    if ($path -in '/mouse','/scroll','/click' -and (Get-Date) -lt $script:quietUntil) { $res.StatusCode = 200; $res.Close(); return }
    if ($req.HttpMethod -eq 'GET' -and ($path -eq '/' -or $path -eq '/remote')) {
      $body = [IO.File]::ReadAllText("$root\remote.html"); $type = 'text/html; charset=utf-8'; $res.Headers['Cache-Control'] = 'no-store'
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/open') {
      $sid = [string]$req.QueryString['site']
      $u = $sites[$sid]
      if (-not $u -and $sid -like 'saved:*') { $u = (Get-Saved | Where-Object { $_.id -eq $sid.Substring(6) } | Select-Object -First 1).url }
      if ($u) {
        $script:afterKind = 'open'; $script:afterArg = $u
        $nm = ([string]$req.QueryString['name']).Trim(); if (-not $nm) { $nm = ([uri]$u).Host -replace '^www\.','' }
        try { [IO.File]::WriteAllText("$data\last.json", (ConvertTo-Json ([ordered]@{ name = $nm.Substring(0,[Math]::Min(40,$nm.Length)); url = $u }) -Compress)) } catch {}
      } else { $status = 400; $body = 'unknown site' }
    }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/features') { $body = $featuresJson; $type = 'application/json; charset=utf-8' }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/sites') { $body = $sitesJson; $type = 'application/json; charset=utf-8' }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/start') { $body = [IO.File]::ReadAllText("$root\start.html"); $type = 'text/html; charset=utf-8'; $res.Headers['Cache-Control'] = 'no-store' }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/cheatsheet') { $body = [IO.File]::ReadAllText("$root\cheatsheet.html"); $type = 'text/html; charset=utf-8' }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/manifest.json') {
      $body = '{"name":"TV Remote","short_name":"TV Remote","start_url":"/","display":"standalone","background_color":"#0e1116","theme_color":"#0e1116","icons":[{"src":"/icon.png","sizes":"512x512","type":"image/png"}]}'
      $type = 'application/manifest+json'
    }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/icon.png') {
      $b = [IO.File]::ReadAllBytes("$root\icon.png"); $res.ContentType = 'image/png'; $res.ContentLength64 = $b.Length; $res.Headers['Cache-Control'] = 'max-age=604800'
      $res.OutputStream.Write($b, 0, $b.Length); $res.Close(); return
    }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/last') {
      $l = Get-Last; if ($l) { $body = ConvertTo-Json ([ordered]@{ name = [string]$l.name; url = [string]$l.url }) -Compress; $type = 'application/json; charset=utf-8' } else { $status = 404; $body = 'none' }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/fix') { $script:afterKind = 'fix' }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/continue') {
      $l = Get-Last; if ($l -and $l.url) { $script:afterKind = 'open'; $script:afterArg = [string]$l.url } else { $status = 404; $body = 'none' }
    }
    elseif ($req.HttpMethod -eq 'GET' -and $path -eq '/saved') { $body = List-Json (Get-Saved); $type = 'application/json; charset=utf-8' }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/current') {
      $c = Get-CurrentPage; $script:quietUntil = (Get-Date).AddMilliseconds(300)
      if ($c) { $body = ConvertTo-Json ([ordered]@{ url = $c.url; title = $c.title }) -Compress; $type = 'application/json; charset=utf-8' } else { $status = 404; $body = 'no page open' }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/save') {
      $u = [string]$req.QueryString['url']; $n = ([string]$req.QueryString['name']).Trim()
      if ($u -match '^https?://\S+$' -and $n) {
        $n = $n.Substring(0, [Math]::Min(40, $n.Length))
        $list = @(Get-Saved | Where-Object { $_.url -ne $u }) + [pscustomobject]@{ id = [guid]::NewGuid().ToString('N').Substring(0,8); name = $n; url = $u }
        Set-Saved $list
      } else { $status = 400; $body = 'bad site' }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/unsave') {
      $id = [string]$req.QueryString['id']; Set-Saved @(Get-Saved | Where-Object { $_.id -ne $id })
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/search') {
      $q = [string]$req.QueryString['q']
      if ($q.Trim()) { $script:afterKind = 'open'; $script:afterArg = $searchUrl + [uri]::EscapeDataString($q.Trim()) }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/key') {
      switch ($req.QueryString['k']) {
        'playpause'  { [TV.Keys]::Press(0xB3) }
        'volup'      { try { $body = Set-Sound 4 } catch { [TV.Keys]::Press(0xAF); [TV.Keys]::Press(0xAF) } }
        'voldown'    { try { $body = Set-Sound -4 } catch { [TV.Keys]::Press(0xAE); [TV.Keys]::Press(0xAE) } }
        'mute'       { try { $m = -not [TVAudio.Sound]::Muted(); [TVAudio.Sound]::SetMute($m); $body = $(if ($m) { 'muted' } else { 'on' }) } catch { [TV.Keys]::Press(0xAD) } }
        'sound'      { try { [TVAudio.Sound]::PreferTv('Display Audio|HDMI|\bTV\b') | Out-Null; $body = Set-Sound 0; if ([int]$body -lt 25) { [TVAudio.Sound]::SetLevel(40); $body = '40' } } catch {} }
        'fullscreen' { Focus-Brave; [TV.Keys]::Press(0x46) }          # F (video players)
        'space'      { Focus-Brave; [TV.Keys]::Press(0x20) }
        'back'       { $script:afterKind = 'back' }    # Alt+Left
        'closetab'   { $script:afterKind = 'closetab' }    # Ctrl+W
        'home'       { $script:afterKind = 'home' }
        'f11'        { Focus-Brave; [TV.Keys]::Press(0x7A) }
        'enter'      { [TV.Keys]::Press(0x0D) }
        'backspace'  { [TV.Keys]::Press(0x08) }
        'esc'        { Focus-Brave; [TV.Keys]::Press(0x1B) }
        'tab'        { [TV.Keys]::Press(0x09) }
        'up'         { [TV.Keys]::Press(0x26) }
        'down'       { [TV.Keys]::Press(0x28) }
        'left'       { Skip-Video 0x25 }
        'right'      { Skip-Video 0x27 }
        default      { $status = 400; $body = 'unknown key' }
      }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/display') {
      $m = $req.QueryString['m']
      if ($m -in 'external','internal','clone','extend') { Start-Process "$env:WINDIR\System32\DisplaySwitch.exe" -ArgumentList "/$m" } else { $status = 400; $body = 'unknown mode' }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/mouse') {
      $dx = [int][double]$req.QueryString['dx']; $dy = [int][double]$req.QueryString['dy']
      $script:lastTouch = Get-Date
      if ($autoHide) { [TV.Cur]::Show(); $script:lastMove = Get-Date }
      if ($req.QueryString['px']) { [TV.Mover]::Move([Math]::Max(-2000,[Math]::Min(2000,$dx)), [Math]::Max(-2000,[Math]::Min(2000,$dy))) }
      else { [TV.Keys]::mouse_event(0x0001, [Math]::Max(-400,[Math]::Min(400,$dx)), [Math]::Max(-400,[Math]::Min(400,$dy)), 0, [UIntPtr]::Zero) }   # phones that still have the old page open
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/click') {
      if ($req.QueryString['b'] -eq 'right') { [TV.Keys]::mouse_event(0x0008,0,0,0,[UIntPtr]::Zero); [TV.Keys]::mouse_event(0x0010,0,0,0,[UIntPtr]::Zero) }
      else { [TV.Keys]::mouse_event(0x0002,0,0,0,[UIntPtr]::Zero); [TV.Keys]::mouse_event(0x0004,0,0,0,[UIntPtr]::Zero) }
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/scroll') {
      $d = [int][double]$req.QueryString['d']
      [TV.Keys]::mouse_event(0x0800, 0, 0, [Math]::Max(-1200,[Math]::Min(1200,$d)), [UIntPtr]::Zero)
    }
    elseif ($req.HttpMethod -eq 'POST' -and $path -eq '/type') {
      $s = [string]$req.QueryString['t']
      if ($s) { [System.Windows.Forms.SendKeys]::SendWait([regex]::Replace($s, '[+^%~(){}\[\]]', '{$0}')) }
    }
    else { $status = 404; $body = 'not found' }
  } catch { $status = 500; $body = 'error' }
  $bytes = [Text.Encoding]::UTF8.GetBytes($body)
  $res.StatusCode = $status; $res.ContentType = $type; $res.ContentLength64 = $bytes.Length
  $res.OutputStream.Write($bytes, 0, $bytes.Length); $res.Close()
  # Slow actions run after the phone already has its answer
  switch ($script:afterKind) {
    'open' { $a = $script:afterArg; Keep-Full { Open-InBrave $a } }
    'back' { Keep-Full { Focus-Brave; [TV.Keys]::Press(0x12, 0x25) } }
    'closetab' { $had = Get-BraveWin; Focus-Brave; [TV.Keys]::Press(0x11, 0x57); Start-Sleep -Milliseconds 900
                 if ($had -and -not (Get-BraveWin)) { Start-Sleep -Milliseconds 600; Restart-Brave; break }   # it was the only tab: open what they were watching again
                 $p = Get-BraveWin; if ($p -and -not [TV.Keys]::IsFull($p.MainWindowHandle)) { [TV.Keys]::SetForegroundWindow($p.MainWindowHandle) | Out-Null; [TV.Keys]::Press(0x7A) } }   # pop-ups knock Brave out of full screen
    'fix'  { Start-Process "$env:WINDIR\System32\DisplaySwitch.exe" -ArgumentList '/clone'
             try { [TVAudio.Sound]::PreferTv('Display Audio|HDMI|\bTV\b') | Out-Null; [TVAudio.Sound]::SetMute($false); if ([TVAudio.Sound]::Level() -lt 25) { [TVAudio.Sound]::SetLevel(40) } } catch {}
             Restart-Brave }
    'home' { $bw = Get-BraveWin; if ($bw) { $bw.CloseMainWindow() | Out-Null; Start-Sleep -Seconds 2 }; Get-Process brave -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $mySession } | Stop-Process -Force }
  }
  if ($script:afterKind) { $script:quietUntil = (Get-Date).AddMilliseconds(300) }
}


# Auto-hide the mouse pointer when it hasn't moved for a few seconds (TV account only).
Add-Type -Namespace TV -Name Cur -MemberDefinition @"
[DllImport("user32.dll")] static extern IntPtr CreateCursor(IntPtr inst, int x, int y, int w, int h, byte[] andMask, byte[] xorMask);
[DllImport("user32.dll")] static extern bool SetSystemCursor(IntPtr cur, uint id);
[DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d);
[StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
[DllImport("user32.dll")] public static extern bool GetCursorPos(out PT p);
static bool hidden = false;
static readonly uint[] ids = { 32512, 32513, 32514, 32515, 32516, 32642, 32643, 32644, 32645, 32646, 32648, 32649, 32650 };
public static void Hide() {
  if (hidden) return;
  byte[] a = new byte[128], x = new byte[128];
  for (int i = 0; i < 128; i++) a[i] = 0xFF;
  foreach (var id in ids) SetSystemCursor(CreateCursor(IntPtr.Zero, 0, 0, 32, 32, a, x), id);
  hidden = true;
}
public static void Show() { if (!hidden) return; SystemParametersInfo(0x57, 0, IntPtr.Zero, 0); hidden = false; }
"@
$autoHide = [bool]$cfg.hidePointer -and ($env:USERNAME -eq [string]$cfg.tvAccount)
if ($autoHide) { [TV.Cur]::Hide(); [TV.Cur]::Show() }   # start with normal pointers even if a previous run left them hidden
$lastPos = New-Object TV.Cur+PT; $lastMove = Get-Date
function Update-Cursor {
  if (-not $autoHide) { return }
  $p = New-Object TV.Cur+PT; [TV.Cur]::GetCursorPos([ref]$p) | Out-Null
  if ($p.X -ne $script:lastPos.X -or $p.Y -ne $script:lastPos.Y) { $script:lastPos = $p; $script:lastMove = Get-Date; [TV.Cur]::Show() }
  elseif (((Get-Date) - $script:lastMove).TotalSeconds -gt 3) { [TV.Cur]::Hide() }
}
# Laptop screen off while the TV is off (or unplugged), back on when the TV comes back. TV account only.
Add-Type -Namespace TVScr -Name M -MemberDefinition '[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);'
$screenCare = ($cfg.features.dimLaptop -ne $false) -and ($env:USERNAME -eq [string]$cfg.tvAccount); $nextScreen = Get-Date; $screenDark = $false; $darkAt = Get-Date 0
# Never use "monitor off" here: on this laptop it sends the whole PC into Modern Standby.
$panelLevel = 100
try { $panelLevel = [int](Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightness -ErrorAction Stop | Select-Object -First 1).CurrentBrightness; if ($panelLevel -lt 20) { $panelLevel = 100 } } catch {}
function Set-Panel([int]$level) {
  try { $m = Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorBrightnessMethods -ErrorAction Stop | Select-Object -First 1
        Invoke-CimMethod -InputObject $m -MethodName WmiSetBrightness -Arguments @{ Timeout = [uint32]1; Brightness = [byte]$level } -ErrorAction Stop | Out-Null } catch {}
}
function Update-Screen {
  if (-not $screenCare -or (Get-Date) -lt $script:nextScreen) { return }
  $script:nextScreen = (Get-Date).AddSeconds(5)
  try { $mons = @(Get-CimInstance -Namespace root\wmi -ClassName WmiMonitorConnectionParams -ErrorAction Stop | Where-Object Active) } catch { return }
  $tv = @($mons | Where-Object { $_.VideoOutputTechnology -ne 2147483648 }).Count -gt 0     # 0x80000000 = the laptop's own screen
  $own = @($mons | Where-Object { $_.VideoOutputTechnology -eq 2147483648 }).Count -gt 0
  if (-not $tv -and $own) {
    if (-not $script:screenDark) {   # dim once; if someone turns the brightness back up, leave it
      Set-Panel 0; $script:screenDark = $true; $script:darkAt = Get-Date
    }
  } elseif ($tv -and $script:screenDark) {
    Set-Panel $script:panelLevel
    $script:screenDark = $false
  }
}
# Moves the arrow by an exact distance. Plain mouse moves go through Windows' acceleration, which makes the arrow jump when messages bunch up.
Add-Type -Namespace TV -Name Mover -MemberDefinition @"
[StructLayout(LayoutKind.Sequential)] public struct PT { public int X, Y; }
[DllImport("user32.dll")] static extern bool GetCursorPos(out PT p);
[DllImport("user32.dll")] static extern int GetSystemMetrics(int i);
[DllImport("user32.dll")] static extern void mouse_event(uint flags, int dx, int dy, int data, UIntPtr extra);
static double x = -99, y = -99;
public static void Move(int dx, int dy) {
  PT p; if (!GetCursorPos(out p)) return;
  if (Math.Abs(p.X - x) > 2) x = p.X; if (Math.Abs(p.Y - y) > 2) y = p.Y;   // moved by something else: start from there
  if (dx == 0 && dy == 0) return;
  int w = GetSystemMetrics(0), h = GetSystemMetrics(1);
  x = Math.Max(0, Math.Min(w - 1, x + dx)); y = Math.Max(0, Math.Min(h - 1, y + dy));
  mouse_event(0x8001, (int)((x + 0.5) * 65536 / w), (int)((y + 0.5) * 65536 / h), 0, UIntPtr.Zero);
}
"@
$lastTouch = Get-Date 0
$startedAt = (Get-Item $PSCommandPath).LastWriteTime
# Only the Windows account that is on screen answers the phone, so the remote always controls what's on the TV.
$mySession = (Get-Process -Id $PID).SessionId
$listener = $null; $pending = $null; $quietUntil = Get-Date; $lastUse = Get-Date; $lastUseWritten = Get-Date 0; $nextAudio = Get-Date
while ($true) {
  $active = ([TV.Keys]::WTSGetActiveConsoleSessionId() -eq [uint32]$mySession)
  if ($active -and -not $listener) {
    try { $listener = New-Object System.Net.HttpListener; $listener.Prefixes.Add("http://+:$port/"); $listener.Start(); $pending = $listener.GetContextAsync() }
    catch { $listener = $null; Start-Sleep -Seconds 2; continue }
  }
  if (-not $active -and $listener) { try { $listener.Close() } catch {}; $listener = $null; $pending = $null }
  if ($listener) {
    try {
      if ($pending.Wait(250)) { try { Handle-Request $pending.Result } catch {}; $pending = $listener.GetContextAsync() }
    } catch { try { $listener.Close() } catch {}; $listener = $null; $pending = $null; Start-Sleep -Seconds 1; continue }   # start a fresh listener next round
    Update-Cursor
    $idle = ((Get-Date) - $lastTouch).TotalSeconds -gt 2   # the slower checks wait while someone is moving the arrow
    if ($idle) { Update-Screen }
    if ($idle -and (Get-Date) -gt $nextAudio) { $nextAudio = (Get-Date).AddSeconds(30); try { [TVAudio.Sound]::PreferTv('Display Audio|HDMI|\bTV\b') | Out-Null } catch {} }
    if ($lastUse -gt $lastUseWritten.AddMinutes(1)) { try { Set-Content "$data\lastuse.txt" $lastUse.ToString('o') -ErrorAction Stop; $lastUseWritten = $lastUse } catch {} }
  } else { Start-Sleep -Seconds 1 }
  if ((Get-Item $PSCommandPath).LastWriteTime -gt $startedAt) { break }   # this file was updated: quit, and the watchdog starts the new version
}