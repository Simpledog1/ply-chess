; Inno Setup script for the kiv Windows installer.
; Build the app first:  flutter build windows --release
; Then:                 ISCC.exe installer\kiv.iss
; Output:               build\installer\kiv-Setup-<version>.exe

#define AppVersion "1.10.0"

[Setup]
; Keep this AppId fixed so new versions upgrade the existing install.
AppId={{FC92003B-6D53-4B32-8F12-4637AEF9C7BA}
AppName=kiv
AppVersion={#AppVersion}
AppVerName=kiv {#AppVersion}
AppPublisher=Simpledog1
AppCopyright=Copyright (c) 2026 Simpledog1
AppPublisherURL=https://github.com/Simpledog1/kiv-chess
AppSupportURL=https://github.com/Simpledog1/kiv-chess/issues
AppComments=Personal chess analysis with Stockfish.
; Per-user install: no administrator rights needed.
PrivilegesRequired=lowest
PrivilegesRequiredOverridesAllowed=dialog
DefaultDirName={autopf}\kiv
DisableProgramGroupPage=yes
DisableDirPage=auto
OutputDir=..\build\installer
OutputBaseFilename=kiv-Setup-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\kiv.exe
UninstallDisplayName=kiv
LicenseFile=installer_license.txt
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; Close a running kiv before upgrading or uninstalling.
CloseApplications=yes

[Tasks]
Name: "desktopicon"; Description: "Create a &desktop shortcut"; GroupDescription: "Shortcuts:"; Flags: unchecked

[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Excludes: "Ply.exe"; Flags: recursesubdirs createallsubdirs ignoreversion

; Up to 1.10.0 the app was called Ply; an upgrade stays in its folder.
[InstallDelete]
Type: files; Name: "{app}\Ply.exe"
Type: files; Name: "{autoprograms}\Ply.lnk"
Type: files; Name: "{autodesktop}\Ply.lnk"
; The Voxel and Shogun piece sets were removed; an upgrade takes their files too.
Type: filesandordirs; Name: "{app}\data\flutter_assets\assets\pieces\voxel"
Type: filesandordirs; Name: "{app}\data\flutter_assets\assets\pieces\shogun"

[Icons]
Name: "{autoprograms}\kiv"; Filename: "{app}\kiv.exe"; Comment: "Chess analysis with Stockfish"
Name: "{autodesktop}\kiv"; Filename: "{app}\kiv.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\kiv.exe"; Description: "Launch kiv"; Flags: nowait postinstall skipifsilent

; Settings and saved history live in %APPDATA%\Simpledog1\kiv and are kept on
; uninstall, so reinstalling keeps them. Delete them from kiv (Settings ->
; Profiles & privacy) before uninstalling to remove everything.
