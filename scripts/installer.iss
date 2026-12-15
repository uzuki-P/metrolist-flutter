[Setup]
AppId=dev.uzukip.metrolist_flutter
AppName=Metrolist Flutter
AppVersion={#AppVersion}
DefaultDirName={localappdata}\Programs\Metrolist Flutter
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\build
OutputBaseFilename=metrolist-flutter-{#AppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\metrolist_flutter.exe
Compression=lzma2/fast
SolidCompression=yes
LicenseFile=..\LICENSE
[Files]
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion
Source: "..\LICENSE"; DestDir: "{app}"
Source: "..\PLUS_NOTICES.md"; DestDir: "{app}"
Source: "..\README.md"; DestDir: "{app}"
[Icons]
Name: "{userprograms}\Metrolist Flutter"; Filename: "{app}\metrolist_flutter.exe"
