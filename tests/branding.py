"""Keep the public name separate from existing local storage, model and app IDs."""
from pathlib import Path
from xml.etree import ElementTree as ET
import plistlib

root = Path(__file__).resolve().parents[1]
mac = root / "macos"
win = root / "windows"
info = plistlib.loads((mac / "Info.plist").read_bytes())
assert info["CFBundleDisplayName"] == info["CFBundleName"] == "Glimmer"
assert info["CFBundleIdentifier"] == "org.museglimmer.mac"
assert info["CFBundleExecutable"] == "MuseGlimmer"
assert info["CFBundleIconFile"] == "Muse.icns"
assert '"Muse Glimmer/Chats"' in (mac / "Muse.swift").read_text(encoding="utf8")
assert ET.parse(win / "Shell.xaml").getroot().get("Title") == "Glimmer"
proj = ET.parse(win / "MuseGlimmer.csproj")
assert proj.findtext(".//Product") == "Glimmer"
assert proj.findtext(".//AssemblyName") == "MuseGlimmer"
assert proj.findtext(".//ApplicationIcon") == "app.ico"
assert 'LocalApplicationData),"MuseGlimmer"' in (win / "Library.cs").read_text(encoding="utf8")
setup = (win / "install.iss").read_text(encoding="utf-8-sig").splitlines()
for line in ["AppName=Glimmer", "AppId=MuseGlimmer.Windows", "UsePreviousAppDir=yes",
             "SetupIconFile=app.ico", "AppVersion=" + info["CFBundleShortVersionString"]]:
    assert line in setup, line
assert info["CFBundleShortVersionString"] == proj.findtext(".//Version")
print("PASS Glimmer names, versions, original app IDs, icons and storage paths")

# Keep the public link exceptions narrow across native builds and Git metadata.
import runpy
privacy=runpy.run_path(str(root/'privacy_scan.py'))
owner='L'+'iuyiLab'
endpoint='https://github.com/'+owner+'/Glimmer'
lower=privacy['package_lower']
for encoding in ['utf8','utf-16le']:
    marker=owner.lower().encode(encoding)
    for suffix in ['', '/blob/main/docs/models.md']:
        assert marker not in lower((endpoint+suffix+'\0').encode(encoding))
    for item in [endpoint+'Private',endpoint+'/other','/'+ 'Users/'+owner+'/demo',owner,endpoint+'\0'+owner]:
        assert marker in lower((item+'\0').encode(encoding))
metadata=privacy['public_commit_metadata']
system='committer GitHub <noreply'+'@github.com> 0 +0000'
# Only the verified GitHub account ID may match, even for the same public name.
address='author '+owner+' <51122056+'+owner+'@users.noreply.github.com> 0 +0000'
assert metadata(system+'\n'+address)=='committer GitHub 0 +0000\nauthor public-owner 0 +0000'
assert metadata(address.replace('author ', 'committer '))=='committer public-owner 0 +0000'
for line in (system.replace('noreply','private'), address.replace('users.noreply.',''),
             address.replace('51122056+', '1+'), address.replace('51122056+', '51122057+'),
             address.replace('+'+owner, '+Other'), owner+' private', address+' extra'):
    assert metadata(line)==line
assert metadata(system+'\n\n'+address).endswith('\n\n'+address)
print('PASS exact public URLs and GitHub attribution only')
