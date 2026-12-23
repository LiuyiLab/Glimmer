#!/bin/bash
set -eu
cd "$(dirname "$0")"
python3 ../privacy_scan.py
out="$PWD/dist"
mkdir -p "$out"
stage=$(mktemp -d "$out/stage.XXXXXX")
app="$stage/Glimmer.app"
mkdir -p "$app/Contents/"{Resources,MacOS}
cp Info.plist "$app/Contents/"
python3 ../study/pack.py "$app/Contents/Resources/Study.html"
cp Muse.icns Setup.command "$app/Contents/Resources/"
bash docs/manual.sh "$stage/使用说明.html"
cp "$stage/使用说明.html" "$out/Glimmer-2.5.0-Guide.html"
ln -s /Applications "$stage/Applications"
compile(){
 xcrun swiftc -target arm64-apple-macos14.0 -swift-version 5 -parse-as-library -module-cache-path "$out/cache" Muse.swift Study.swift Modes.swift MCP.swift Compute.swift LocalModel.swift LocalIndex.swift Hybrid.swift Guide.swift Catalog.swift Download.swift Materials.swift Library.swift Reading.swift Knowledge.swift LibraryClassifier.swift Research.swift FolderSync.swift Original.swift "$@"
}
(
 cd ../office
 export RUSTFLAGS="--remap-path-prefix=$HOME=/local --remap-path-prefix=${CARGO_HOME:-$HOME/.cargo}=/cargo"
 cargo test --locked
 cargo build --locked --release
 python3 notices.py
 python3 fixtures.py "$out/fixtures"
)
cp ../office/target/release/glimmer-office "$out/glimmer-office"
cp "$out/glimmer-office" "$app/Contents/MacOS/"
cp ../office/target/Office-Licenses.txt "$app/Contents/Resources/"
strip -x "$app/Contents/MacOS/glimmer-office"
codesign --force --sign - "$app/Contents/MacOS/glimmer-office"
compile -D TEST HistoryTests.swift -o "$out/tests"
"$out/tests" --office
compile -O -o "$app/Contents/MacOS/MuseGlimmer"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
python3 ../tests/mcp_stdio.py "$app/Contents/MacOS/MuseGlimmer"
python3 ../privacy_scan.py --package "$stage"
cd "$out"
file=Glimmer-2.5.0-arm64.dmg
hdiutil create -ov -srcfolder "$stage" -volname "Glimmer 2.5.0" -format UDZO "$file"
hdiutil verify "$file"
shasum -a 256 "$file" > SHA256SUMS
