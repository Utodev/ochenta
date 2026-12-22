; The Windows installer of ochenta (Inno Setup 6), made by package.sh:
;   ISCC /DVersion=YYYYMMDDHHMM /DFiles=folder-of-the-unpacked-.zip /Ooutput-folder ochenta.iss
; It installs for the current user, with no administrator rights: ochenta writes ochenta.ini and
; zxnext.img next to the program, so its folder must be one the user can write in.
#ifndef Version
  #error Version is missing: run package.sh
#endif
#ifndef Files
  #error Files is missing: run package.sh
#endif

[Setup]
AppId={{7D0B2C5E-3A64-4C0B-9E57-0C8A80E64B80}
AppName=ochenta
AppVersion={#Version}
AppVerName=ochenta {#Version}
AppPublisher=Uto
AppPublisherURL=https://github.com/Utodev/ochenta
AppSupportURL=https://github.com/Utodev/ochenta/issues
AppUpdatesURL=https://github.com/Utodev/ochenta/releases
VersionInfoVersion={#Int(Copy(Version, 1, 4))}.{#Int(Copy(Version, 5, 2))}.{#Int(Copy(Version, 7, 2))}.{#Int(Copy(Version, 9, 4))}
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\ochenta
DisableProgramGroupPage=yes
DefaultGroupName=ochenta
LicenseFile={#Files}\LICENSE
SetupIconFile=..\src\ochenta.ico
UninstallDisplayIcon={app}\ochenta.exe
OutputBaseFilename=ochenta-{#Version}-windows-setup
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern

[Languages]
Name: "en"; MessagesFile: "compiler:Default.isl"
Name: "es"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "fr"; MessagesFile: "compiler:Languages\French.isl"
Name: "pt"; MessagesFile: "compiler:Languages\BrazilianPortuguese.isl"
Name: "de"; MessagesFile: "compiler:Languages\German.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#Files}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs

[Dirs]
; Empty: the ZX Spectrum Next distribution is the user's to add
Name: "{app}\specnext"

[Icons]
Name: "{autoprograms}\ochenta"; Filename: "{app}\ochenta.exe"; WorkingDir: "{app}"
Name: "{autodesktop}\ochenta"; Filename: "{app}\ochenta.exe"; WorkingDir: "{app}"; Tasks: desktopicon

[Run]
Filename: "{app}\ochenta.exe"; Description: "{cm:LaunchProgram,ochenta}"; WorkingDir: "{app}"; Flags: nowait postinstall skipifsilent
