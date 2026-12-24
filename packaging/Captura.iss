#ifndef MyAppVersion
  #define MyAppVersion "0.1.0"
#endif
#ifndef PackageRoot
  #define PackageRoot ".."
#endif
#ifndef OutputPath
  #define OutputPath "..\dist"
#endif

[Setup]
AppId={{05831DB1-0C7F-4113-82D9-DBACBA88E1BB}
AppName=Captura
AppVersion={#MyAppVersion}
AppPublisher=UnGuille
AppPublisherURL=https://github.com/UnGuille/clase-captura
AppSupportURL=https://github.com/UnGuille/clase-captura/issues
AppUpdatesURL=https://github.com/UnGuille/clase-captura/releases
DefaultDirName={localappdata}\Programs\Captura
DefaultGroupName=Captura
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
OutputDir={#OutputPath}
OutputBaseFilename=Captura-{#MyAppVersion}-Setup-x64
SetupIconFile={#PackageRoot}\assets\captura.ico
UninstallDisplayIcon={app}\assets\captura.ico
LicenseFile={#PackageRoot}\LICENSE
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
UsePreviousAppDir=yes
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "Crear un acceso directo en el escritorio"; Flags: unchecked

[Files]
Source: "{#PackageRoot}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\Captura"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File ""{app}\Iniciar.ps1"""; WorkingDir: "{app}"; IconFilename: "{app}\assets\captura.ico"; Flags: runminimized
Name: "{autodesktop}\Captura"; Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File ""{app}\Iniciar.ps1"""; WorkingDir: "{app}"; IconFilename: "{app}\assets\captura.ico"; Tasks: desktopicon; Flags: runminimized

[Run]
Filename: "{sys}\WindowsPowerShell\v1.0\powershell.exe"; Parameters: "-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File ""{app}\Iniciar.ps1"""; Description: "Abrir Captura"; Flags: nowait postinstall skipifsilent

[UninstallDelete]
Type: files; Name: "{app}\runtime\AutoHotkey64.exe"
Type: files; Name: "{app}\runtime\LICENSE-AutoHotkey.txt"
Type: dirifempty; Name: "{app}\runtime"
