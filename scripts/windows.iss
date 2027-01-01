[Setup]
AppId=org.tinywhis.desktop
AppName=TinyWhis
AppVersion={#Version}
DefaultDirName={localappdata}\Programs\TinyWhis
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
OutputBaseFilename=TinyWhis-Windows
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
DisableProgramGroupPage=yes
LicenseFile={#Source}\LICENSE

[Files]
Source: "{#Source}\*"; DestDir: "{app}"; Flags: recursesubdirs ignoreversion

[Icons]
Name: "{userprograms}\TinyWhis"; Filename: "{app}\python\pythonw.exe"; Parameters: """{app}\desktop\app.py"""; WorkingDir: "{app}"

[Run]
Filename: "{app}\python\pythonw.exe"; Parameters: """{app}\desktop\app.py"""; WorkingDir: "{app}"; Description: "Launch TinyWhis"; Flags: postinstall nowait skipifsilent
