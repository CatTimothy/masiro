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
AppName={cm:AppName}
AppVersion={#AppVersion}
AppVerName={cm:AppName} {#AppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}/issues
AppUpdatesURL={#MyAppURL}/releases
DefaultDirName={autopf}\{cm:AppName}
DefaultGroupName={cm:AppName}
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
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[CustomMessages]
english.AppName=Masiro
english.CreateDesktopIcon=Create a desktop shortcut
english.AdditionalIcons=Additional icons:
english.LaunchApp=Launch Masiro
chinesesimplified.AppName=真白萌
chinesesimplified.CreateDesktopIcon=创建桌面快捷方式
chinesesimplified.AdditionalIcons=附加图标：
chinesesimplified.LaunchApp=启动真白萌
chinesetraditional.AppName=真白萌
chinesetraditional.CreateDesktopIcon=建立桌面捷徑
chinesetraditional.AdditionalIcons=其他圖示：
chinesetraditional.LaunchApp=啟動真白萌

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{autoprograms}\{cm:AppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{cm:AppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchApp}"; Flags: nowait postinstall skipifsilent
