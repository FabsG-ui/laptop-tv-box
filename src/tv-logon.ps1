# Runs when the TV account signs in: QR wallpaper, clean desktop, no screensaver.
$ErrorActionPreference = 'SilentlyContinue'
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value 10
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name TileWallpaper -Value 0
Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name ScreenSaveActive -Value 0
Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name HideIcons -Value 1
& "$PSScriptRoot\update-qr.ps1" -Force   # draws the QR for this PC's current address and sets it as wallpaper
