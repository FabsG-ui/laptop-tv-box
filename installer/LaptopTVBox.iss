; Inno Setup script: builds LaptopTVBox-Setup.exe, a normal Windows installer that runs install.ps1.
; Build with Inno Setup 6:  iscc installer\LaptopTVBox.iss

#define AppName "Laptop TV Box"
#define AppVersion "0.3.0"

[Setup]
AppId={{3C1E6F0A-7B2D-4E55-9A61-5E8C2B9D4F10}
AppName={#AppName}
AppVersion={#AppVersion}
AppPublisher=Laptop TV Box
DefaultDirName={autopf}\LaptopTVBox
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=admin
OutputDir=..\dist
OutputBaseFilename=LaptopTVBox-Setup
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
UninstallDisplayName={#AppName}

[Files]
Source: "..\install.ps1";   DestDir: "{tmp}\ltvb"; Flags: deleteafterinstall
Source: "..\uninstall.ps1"; DestDir: "{app}"
Source: "..\src\*";         DestDir: "{tmp}\ltvb\src"; Flags: recursesubdirs deleteafterinstall

[Tasks]
Name: "tvaccount"; Description: "Create a separate 'TV' account that signs in by itself"
Name: "tvaccount\kiosk"; Description: "Lock the TV account to the browser (kiosk mode, not on Windows Home)"; Flags: unchecked
Name: "brave"; Description: "Install Brave and set it up for TV (no sign-in, pop-ups blocked, ad blocker)"
Name: "power"; Description: "Never sleep, and no lock screen after waking up"
Name: "updates"; Description: "Don't let Windows Update restart the PC while someone is signed in"
Name: "f_help";     Description: "Help button with one-tap fixes (TV is black, no sound, frozen...)"; GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_continue"; Description: "Continue watching";                                       GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_search";   Description: "Where can I watch it? (search for a film or show)";      GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_saved";    Description: "Save sites from the phone";                               GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_keyboard"; Description: "Type on the TV from the phone";                           GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_touchpad"; Description: "Touchpad and scroll bar";                                 GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_display";  Description: "Choose picture on TV, laptop or both";                    GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_volcap";   Description: "Louder stops at 80% (protects ears and speakers)";        GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_nightly";  Description: "Refresh the browser at night to keep it fast";            GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_dim";      Description: "Dim the laptop screen while the TV is off";               GroupDescription: "Phone remote features (untick what you don't want):"
Name: "f_pointer";  Description: "Hide the mouse arrow on the TV when it isn't moving";     GroupDescription: "Phone remote features (untick what you don't want):"

[UninstallRun]
Filename: "powershell.exe"; Parameters: "-NoProfile -ExecutionPolicy Bypass -File ""{app}\uninstall.ps1"" -RemoveTvAccount -KeepProgramFiles"; Flags: runhidden waituntilterminated; RunOnceId: "LTVBUninstall"

[Code]
function InstallArgs(): String;
var
  Off: String;
begin
  Result := '';
  if WizardIsTaskSelected('tvaccount') then Result := Result + ' -TvAccount TV -AutoSignIn';
  if WizardIsTaskSelected('tvaccount\kiosk') then Result := Result + ' -Kiosk';
  if WizardIsTaskSelected('brave') then Result := Result + ' -InstallBrave -BravePolicies';
  if WizardIsTaskSelected('power') then Result := Result + ' -TunePower';
  if WizardIsTaskSelected('updates') then Result := Result + ' -NoUpdateRestarts';
  Off := '';
  if not WizardIsTaskSelected('f_help') then Off := Off + ',help';
  if not WizardIsTaskSelected('f_continue') then Off := Off + ',continue';
  if not WizardIsTaskSelected('f_search') then Off := Off + ',search';
  if not WizardIsTaskSelected('f_saved') then Off := Off + ',saved';
  if not WizardIsTaskSelected('f_keyboard') then Off := Off + ',keyboard';
  if not WizardIsTaskSelected('f_touchpad') then Off := Off + ',touchpad';
  if not WizardIsTaskSelected('f_display') then Off := Off + ',display';
  if not WizardIsTaskSelected('f_volcap') then Off := Off + ',volumeCap';
  if not WizardIsTaskSelected('f_nightly') then Off := Off + ',nightly';
  if not WizardIsTaskSelected('f_dim') then Off := Off + ',dimLaptop';
  if not WizardIsTaskSelected('f_pointer') then Off := Off + ',pointer';
  if Off <> '' then Result := Result + ' -Disable ' + Copy(Off, 2, Length(Off) - 1);
end;

// Run the setup script and tell the user plainly if it failed, instead of always showing "Finished".
procedure CurStepChanged(CurStep: TSetupStep);
var
  Code: Integer;
begin
  if CurStep = ssPostInstall then
  begin
    WizardForm.StatusLabel.Caption := 'Setting up the TV box...';
    if not Exec('powershell.exe',
      '-NoProfile -ExecutionPolicy Bypass -File "' + ExpandConstant('{tmp}\ltvb\install.ps1') + '" -InstallDir "' + ExpandConstant('{app}') + '"' + InstallArgs(),
      '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
      MsgBox('Setup could not finish. Details are in ' + ExpandConstant('{commonappdata}') + '\LaptopTVBox\install.log' + #13#10 +
             'Ask the person helping you to look at it, or run setup again.', mbError, MB_OK);
  end;
end;
