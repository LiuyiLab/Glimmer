#!/bin/bash
set -eu
cd "$(dirname "$0")"
python3 ../privacy_scan.py
out="$PWD/dist"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
app="$stage/Muse Glimmer.app"
mkdir -p "$app/Contents/"{Resources,MacOS}
cp Info.plist "$app/Contents/"
cp Muse.icns Setup.command "$app/Contents/Resources/"
bash docs/manual.sh "$stage/使用说明.html"
cp "$stage/使用说明.html" "$out/Muse-Glimmer-1.7.0-Guide.html"
ln -s /Applications "$stage/Applications"
compile(){
 xcrun swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -module-cache-path "$out/cache" Muse.swift LocalIndex.swift Guide.swift Catalog.swift Download.swift Materials.swift Library.swift Reading.swift Knowledge.swift Research.swift FolderSync.swift Original.swift "$@"
}
compile -D TEST HistoryTests.swift -o "$out/tests"
"$out/tests"
compile -O -o "$app/Contents/MacOS/MuseGlimmer"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
python3 ../privacy_scan.py --package "$stage"
cd "$out"
file=Muse-Glimmer-1.7.0-arm64.dmg
hdiutil create -ov -srcfolder "$stage" -volname "Muse Glimmer 1.7.0" -format UDZO "$file"
hdiutil verify "$file"
shasum -a 256 "$file" > SHA256SUMS
