#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ ${1:-} == --universal ]]; then
    for arch in arm64 x86_64; do
        swift build -j 2 -c release --product KeyboardStatistics --triple "$arch-apple-macosx"
    done
    mkdir -p build
    lipo -create .build/{arm64,x86_64}-apple-macosx/release/KeyboardStatistics -output build/KeyboardStatistics
    binary=build/KeyboardStatistics
else
    swift build -j 2 -c release --product KeyboardStatistics
    binary=.build/release/KeyboardStatistics
fi
app="build/键盘统计.app"
rm -rf "$app/Contents/Resources/Layouts"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Layouts" "$app/Contents/Resources/Licenses"
cp Resources/Icons/*.icns Resources/keyboards.sqlite "$app/Contents/Resources/"
cp LICENSE Resources/Licenses/* "$app/Contents/Resources/Licenses/"
cp Resources/Layouts/*.json "$app/Contents/Resources/Layouts/"
install -m 755 "$binary" "$app/Contents/MacOS/KeyboardStatistics"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>KeyboardStatistics</string>
    <key>CFBundleIconFile</key><string>C-355.icns</string>
    <key>CFBundleIdentifier</key><string>io.github.toenola.keyboard-statistics</string>
    <key>CFBundleName</key><string>键盘统计</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.1</string>
    <key>CFBundleVersion</key><string>2</string>
    <key>CFBundleDevelopmentRegion</key><string>zh-Hans</string>
    <key>CFBundleLocalizations</key><array><string>zh-Hans</string></array>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign "Keyboard Statistics Local Signing" "$app"
echo "$app"
