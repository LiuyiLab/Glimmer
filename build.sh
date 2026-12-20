#!/bin/bash
set -eu
cd "$(dirname "$0")"
out="$PWD/dist"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
app="$stage/Muse Glimmer.app"
mkdir -p "$app/Contents/"{Resources,MacOS}
cp Info.plist "$app/Contents/"
cp Muse.icns Setup.command "$app/Contents/Resources/"
cp README.md "$stage/使用说明.md"
sed -i "" "s|(LICENSE)|(https://github.com/LiuyiLab/Muse-Glimmer-Mac/blob/v1.2/LICENSE)|g" "$stage/使用说明.md"
mkdir -p "$stage/docs/images"
cp docs/images/* "$stage/docs/images/"
cp docs/setup.md "$stage/docs/"
sed -i "" "s|../README.md|https://github.com/LiuyiLab/Muse-Glimmer-Mac#readme|g; s|../Catalog.swift|https://github.com/LiuyiLab/Muse-Glimmer-Mac/blob/v1.2/Catalog.swift|g; s|../Setup.command|https://github.com/LiuyiLab/Muse-Glimmer-Mac/blob/v1.2/Setup.command|g" "$stage/docs/setup.md"
ln -s /Applications "$stage/Applications"
compile(){
 xcrun swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -module-cache-path "$out/cache" Muse.swift Guide.swift Catalog.swift Download.swift "$@"
}
compile -D TEST HistoryTests.swift -o "$out/tests"
"$out/tests"
compile -O -o "$app/Contents/MacOS/MuseGlimmer"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
cd "$out"
file=Muse-Glimmer-1.2-arm64.dmg
hdiutil create -ov -srcfolder "$stage" -volname "Muse Glimmer 1.2" -format UDZO "$file"
hdiutil verify "$file"
shasum -a 256 "$file" > SHA256SUMS
