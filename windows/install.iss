[Setup]
AppId=MuseGlimmer.Windows
AppName=Glimmer
AppVersion=2.4.0
AppVerName=Glimmer 2.4.0
AppPublisher=Glimmer Contributors
AppPublisherURL=https://github.com/LiuyiLab/Glimmer
DefaultDirName={localappdata}\Programs\Glimmer
UsePreviousAppDir=yes
DefaultGroupName=Glimmer
DisableProgramGroupPage=yes
DisableDirPage=yes
PrivilegesRequired=lowest
MinVersion=10.0.19041
ArchitecturesAllowed=x64
ArchitecturesInstallIn64BitMode=x64
OutputDir=out\release
OutputBaseFilename=Glimmer-2.4.0-Windows-x64-Setup
SetupIconFile=app.ico
UninstallDisplayIcon={app}\MuseGlimmer.exe
Compression=lzma2/fast
SolidCompression=yes
WizardStyle=modern
DisableReadyPage=no
DisableWelcomePage=yes
DisableFinishedPage=no
CloseApplications=yes
RestartApplications=no
[Messages]
SetupWindowTitle=安装 %1
SetupAppTitle=安装程序
ButtonBack=上一步(&B)
ButtonNext=下一步(&N)
ButtonCancel=取消
ButtonInstall=安装(&I)
ButtonFinish=完成(&F)
WizardReady=准备安装
ReadyLabel1=即将为当前 Windows 用户安装 [name]，并创建桌面快捷方式。
ReadyLabel2a=点击「安装」继续。模型将在首次打开客户端后单独下载。
ReadyMemoDir=安装位置：
WizardInstalling=正在安装
InstallingLabel=正在将 [name] 安装到你的电脑，请稍候。
StatusExtractFiles=正在写入程序文件…
FinishedHeadingLabel=安装完成
FinishedLabel=[name] 已安装。可从桌面打开，首次使用请先进入「模型与环境」。
[Files]
Source: "out\package\glimmer-office.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "out\package\Office-Licenses.txt"; DestDir: "{app}"; Flags: ignoreversion
Source: "out\package\MuseGlimmer.exe"; DestDir: "{app}"; Flags: ignoreversion
Source: "out\package\Guide.html"; DestDir: "{app}"; Flags: ignoreversion
Source: "out\package\LICENSE"; DestDir: "{app}"; Flags: ignoreversion
Source: "out\package\NOTICE.md"; DestDir: "{app}"; Flags: ignoreversion
[Icons]
Name: "{autoprograms}\Glimmer"; Filename: "{app}\MuseGlimmer.exe"
Name: "{autodesktop}\Glimmer"; Filename: "{app}\MuseGlimmer.exe"
[Run]
Filename: "{app}\MuseGlimmer.exe"; Description: "打开 Glimmer"; Flags: nowait postinstall skipifsilent
Filename: "{app}\Guide.html"; Description: "查看离线图文指南"; Flags: shellexec postinstall skipifsilent unchecked

[Code]
procedure RemoveOldShortcut(const LinkPath: String);
var
  Shell, Link: Variant;
begin
  if not FileExists(LinkPath) then Exit;
  try
    Shell := CreateOleObject('WScript.Shell');
    Link := Shell.CreateShortcut(LinkPath);
    if (CompareText(Link.TargetPath, ExpandConstant('{app}\MuseGlimmer.exe')) = 0)
      and (Link.Arguments = '') then
      DeleteFile(LinkPath);
  except
    Log('Could not verify the previous shortcut. Leaving it in place.');
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then begin
    if FileExists(ExpandConstant('{autoprograms}\Glimmer.lnk')) then
      RemoveOldShortcut(ExpandConstant('{autoprograms}\Muse Glimmer.lnk'));
    if FileExists(ExpandConstant('{autodesktop}\Glimmer.lnk')) then
      RemoveOldShortcut(ExpandConstant('{autodesktop}\Muse Glimmer.lnk'));
  end;
end;
