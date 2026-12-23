$ErrorActionPreference = 'Stop'
dotnet publish -c Release -r win-x64 --self-contained true -p:PublishSingleFile=true -p:IncludeNativeLibrariesForSelfExtract=true -p:EnableCompressionInSingleFile=true -o out/package
if ($LASTEXITCODE) { throw 'Publish failed' }
Copy-Item ../office/target/release/glimmer-office.exe, ../office/target/Office-Licenses.txt out/package/
Copy-Item ../LICENSE, NOTICE.md out/package/
python guide.py
if ($LASTEXITCODE) { throw 'Guide generation failed' }
python ../privacy_scan.py --package windows/out/package
if ($LASTEXITCODE) { throw 'Blocked package' }
$compiler = 'C:\Program Files (x86)\Inno Setup 6\ISCC.exe'
& $compiler /Qp install.iss
if ($LASTEXITCODE) { throw 'Installer build failed' }
$installer = (Get-ChildItem out/release/*Setup.exe).FullName
$dest = Join-Path $env:RUNNER_TEMP "Glimmer Check"
$shell = New-Object -ComObject WScript.Shell
$desktop = [Environment]::GetFolderPath('DesktopDirectory')
$old = Join-Path $desktop 'Muse Glimmer.lnk'
if ($env:GITHUB_ACTIONS -eq 'true' -and !(Test-Path $old)) {
    $legacy = $shell.CreateShortcut($old)
    $legacy.TargetPath = "$dest\MuseGlimmer.exe"
    $legacy.Save()
}
$inst = Start-Process $installer -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',"/DIR=""$dest""") -Wait -PassThru
if ($inst.ExitCode) {throw "Installation failed: $($inst.ExitCode)"}
$link = Join-Path $desktop 'Glimmer.lnk'
if (!(Test-Path $link) -or $shell.CreateShortcut($link).TargetPath -ne "$dest\MuseGlimmer.exe") {throw 'Wrong desktop shortcut'}
if ($legacy -and (Test-Path $old)) {throw 'Legacy shortcut still present'}
if ((Get-Item "$dest/MuseGlimmer.exe").VersionInfo.ProductName -ne 'Glimmer') {throw 'Wrong product name'}
foreach($name in @('MuseGlimmer.exe','glimmer-office.exe','Office-Licenses.txt','Guide.html','LICENSE','NOTICE.md')){
    if ((Get-FileHash "$dest/$name").Hash -ne (Get-FileHash "out/package/$name").Hash) { throw "Wrong payload: $name" }
}
python ../tests/mcp_stdio.py "$dest/MuseGlimmer.exe"
if ($LASTEXITCODE) { throw "Installed MCP check failed" }
Push-Location out
Remove-Item checks.txt -ErrorAction SilentlyContinue
$check = Start-Process "$dest/MuseGlimmer.exe" -ArgumentList '--check' -PassThru -Wait
Get-Content checks.txt
if ($check.ExitCode) {throw 'Installed client failed smoke test'}
$study = Start-Process "$dest/MuseGlimmer.exe" -ArgumentList '--check-study' -PassThru -Wait
if ($study.ExitCode) { if(Test-Path study-error.txt){ Get-Content study-error.txt }; throw 'Installed offline WebView2 study UI failed' }
Write-Host 'PASS: installed study bridge, packaged JavaScript and WebView2'
$render = Start-Process "$dest/MuseGlimmer.exe" -ArgumentList '--preview' -PassThru -Wait
if ($render.ExitCode) {throw 'Installed client failed to open its UI'}
$uninstall = Start-Process "$dest/unins000.exe" -ArgumentList '/VERYSILENT /NORESTART' -PassThru -Wait
if ($uninstall.ExitCode -or (Test-Path "$dest/MuseGlimmer.exe")) {throw 'Uninstall failed'}
Write-Host 'PASS: installation, UI, local inference and uninstallation'
Copy-Item package/Guide.html release/Glimmer-2.3.0-Windows-Guide.html
Get-ChildItem release -File | ForEach-Object { '{0}  {1}' -f (Get-FileHash $_.FullName).Hash.ToLower(),$_.Name } | Set-Content SHA256SUMS -Encoding ascii
Move-Item SHA256SUMS release/
Pop-Location
python ../privacy_scan.py --package windows/out/release
if ($LASTEXITCODE) {throw 'Blocked distribution'}
