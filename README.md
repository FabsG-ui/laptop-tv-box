# Laptop TV Box

Turn an old Windows laptop into a TV streaming box. Plug it into the TV with HDMI, and your phone becomes the remote. There's no app to install.

It's made for people who aren't into tech. A family member sets it up once, prints a one-page guide, and after that it just works.

## What you get

- **A phone remote** that works in any phone browser and can be added to the home screen as a "TV Remote" icon:
  - Play / Pause, Back 10s, Skip 10s
  - Louder, Quieter and Mute, showing the volume level. It never goes past 80% by accident.
  - Close ad, ← Back, Full screen
  - A touchpad and a scroll bar, plus a keyboard for searches
- **"Continue watching"** reopens the last thing that was on.
- **A Help button** lists problems in plain words: "The TV is black", "No sound", "An ad is in the way" and "It's frozen". Each one fixes itself with one tap.
- **A printable one-page guide** with the QR code, to keep next to the TV.
- **It looks after itself:**
  - A frozen browser restarts on the last site.
  - The remote restarts itself if it stops answering.
  - Sound moves back to the TV after the TV has been on standby.
  - The QR code redraws itself if the PC gets a new address.
  - The browser is refreshed at night, but never while something is playing.
  - Nothing pops up on the TV.
- **Options:**
  - A separate "TV" account that signs in by itself and can be locked to the browser (kiosk mode).
  - Brave set up for TV: pop-ups blocked, ad blocker on, no sign-in.
  - Never sleep, and no lock screen after waking.
  - No surprise Windows Update restarts.

Only legal streaming services are included. You choose the tiles in `config.json`.

### Choosing features

Setup has a page of tick-boxes for the phone remote. Untick anything the person won't need, so the remote stays simple:

| Feature | What it is |
|---|---|
| Help | Help button with one-tap fixes |
| Continue watching | Reopens the last thing that was on |
| Search | "Where can I watch it?" |
| Saved sites | Save sites from the phone |
| Keyboard | Type on the TV from the phone |
| Touchpad | Touchpad and scroll bar |
| Picture on | Choose TV, laptop or both |
| Volume limit | Louder stops at 80% |
| Nightly refresh | Closes the browser at night to keep it fast |
| Dim laptop | Dims the laptop screen while the TV is off |
| Hide arrow | Hides the mouse arrow on the TV when it isn't moving |

From PowerShell, use `-Disable`, for example `.\install.ps1 -All -Disable keyboard,display`. To change your choices later, run setup again. The choices are saved under `"features"` in `config.json`.

## Setting it up (for the helper, about 20 minutes)

1. **Connect the laptop** to the TV with HDMI. Keep it plugged into power. On the TV, choose that HDMI input.
2. **Run `LaptopTVBox-Setup.exe`** and tick the options you want. "TV account", "Brave", "Never sleep" and "Updates" are recommended.
   - If Windows shows **"Windows protected your PC"**, click **More info**, then **Run anyway**. This appears until the installer is code-signed.
   - If something goes wrong, setup says so and writes the details to `C:\ProgramData\LaptopTVBox\install.log`.
3. **Make sure the home Wi-Fi is set to Private.** Go to Settings > Network & internet > Wi-Fi > your network > **Private network**. The phone can't connect while it is set to Public. Guest networks that keep devices apart won't work either.
4. **Restart the laptop.** It should sign in to the TV account by itself and show a QR code on the TV.
5. **Sign in to the streaming services once:**
   - On the laptop, open each service (Netflix, SVT Play and so on) in the TV account and sign in with "remember me" ticked.
   - Play something on each one. If Brave asks to enable **Widevine** (needed for Netflix, Disney+, Viaplay and others), click it and let Brave restart.
6. **Set up their phone:**
   - Scan the QR code on the TV, then use "Add to Home Screen". It's in the Share menu on iPhone and in the ⋮ menu on Android.
   - Name the icon **TV Remote**.
7. **Reserve the laptop's address in the router.** The setting is usually called "DHCP reservation" or "static lease". This keeps the home-screen icon working forever.
8. **Print the guide:** on any computer at home, open `http://<laptop address>:8765/cheatsheet`, write your phone number at the bottom, and print it.

### Setting it up from PowerShell instead

Open PowerShell with "Run as administrator" in this folder, then run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\install.ps1 -All          # or pick: -TvAccount TV -AutoSignIn -Kiosk -InstallBrave -BravePolicies -TunePower -NoUpdateRestarts
```

## Changing the tiles

Edit `C:\ProgramData\LaptopTVBox\config.json`. Each site has:

- `id`: a short unique name
- `name`: the text on the tile
- `url`: must start with `http://` or `https://`
- `group`: the heading the tile appears under
- `note`: optional

Restart the laptop afterwards. Sites can also be saved from the phone: open "More options" under Watch, then "Save the site on the TV".

## Good to know

- **Volume:** leave the laptop's volume alone and use the phone or the TV's own remote.
- **Finished watching:** tap "Stop watching" twice, then turn the TV off. Leave the laptop on.
- **Using the laptop yourself:** sign out when you're done instead of switching user. If you only switch, the remote may type into your apps. If the TV ends up on the sign-in screen, the box puts the TV account back on screen within 2 minutes.
- **Windows updates:** with "no update restarts" on, restart the laptop yourself about once a month so updates can finish.

## Security

- The remote only answers on your home network. The firewall rule only allows the local subnet on Private networks.
- It refuses commands from other websites, including DNS-rebinding tricks, and from unknown host names.
- Anyone on your Wi-Fi who opens the page can control the TV, just like a normal remote in the living room.

## Uninstall

If you used the installer, open Windows Settings > Apps and uninstall it there. That also removes the TV account it created.

If you set it up from PowerShell, run this from an elevated PowerShell:

```powershell
.\uninstall.ps1 -RemoveTvAccount
```

## Building the installer .exe

1. Install [Inno Setup 6](https://jrsoftware.org/isinfo.php).
2. Run:

   ```powershell
   iscc installer\LaptopTVBox.iss
   ```

   The output is `dist\LaptopTVBox-Setup.exe`.
3. Sign it with a code-signing certificate before publishing, so SmartScreen doesn't warn.

## Project layout

```
install.ps1 / uninstall.ps1     setup and removal (every change is recorded and undone)
installer/LaptopTVBox.iss       Inno Setup script for the .exe
src/server.ps1                  the remote's web server (PowerShell, no dependencies)
src/audio.cs                    volume, mute and "sound on the TV" (Windows Core Audio)
src/remote.html                 phone remote, including the Help screen
src/start.html                  TV start page
src/cheatsheet.html             printable one-page guide with the QR code
src/wallpaper.html              QR code wallpaper (drawn into a PNG by update-qr.ps1)
src/icon.png                    home-screen icon
src/start-brave.ps1             opens the browser fresh, in full screen
src/update-qr.ps1               redraws the QR code when the address changes
src/watchdog.ps1                every 2 min, invisible: keeps the TV account on screen and the remote running
src/nightly.ps1                 05:00: closes the browser if unused for 3 hours and nothing is playing
src/tv-logon.ps1                runs when the TV account signs in
src/config.example.json         default sites and settings
```

## License

MIT
