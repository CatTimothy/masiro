; Masiro Windows installer (Inno Setup 6)
; Build with ISCC.exe /DAppVersion=... /DSourceDir=... /DOutputDir=... /DOutputName=... masiro.iss

#ifndef AppVersion
  #define AppVersion "0.0.0"
#endif
#ifndef SourceDir
  #define SourceDir "..\..\build\windows\x64\runner\Release"
#endif
#ifndef OutputDir
  #define OutputDir "..\..\out"
#endif
#ifndef OutputName
  #define OutputName "masiro-windows-setup"
#endif
#ifndef AppIcon
  #define AppIcon "..\runner\resources\app_icon.ico"
#endif
#ifndef LangDir
  #define LangDir "languages"
#endif
#ifndef WizardSmallImage
  #define WizardSmallImage "installer_small.png"
#endif

#define MyAppName "Masiro"
#define MyAppPublisher "Qing-Novel"
#define MyAppURL "https://github.com/Qing-Novel/masiro"
#define MyAppExeName "masiro.exe"

[Setup]
AppId={{7F6AA2E6-6B7A-49F8-867B-F26E17A05774}
AppName={#MyAppName}
AppVersion={#AppVersion}
AppVerName={#MyAppName} {#AppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\Masiro
DefaultGroupName=Masiro
DisableProgramGroupPage=yes
OutputDir={#OutputDir}
OutputBaseFilename={#OutputName}
SetupIconFile={#AppIcon}
WizardSmallImageFile={#WizardSmallImage}
ShowLanguageDialog=auto
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
UninstallDisplayIcon={app}\{#MyAppExeName}
CloseApplications=yes

[Languages]
Name: "english"; MessagesFile: "compiler:Default.isl"
Name: "chinesesimplified"; MessagesFile: "{#LangDir}\ChineseSimplified.isl"
Name: "chinesetraditional"; MessagesFile: "{#LangDir}\ChineseTraditional.isl"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; GroupDescription: "Additional icons:"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\Masiro"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\Masiro"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "Launch Masiro"; Flags: nowait postinstall skipifsilent
