#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/build-app.sh "$@"
app="build/键盘统计.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
arch=$(lipo -archs "$app/Contents/MacOS/KeyboardStatistics" | tr " " "-")
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "$app" "$stage/键盘统计.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -volname 键盘统计 -srcfolder "$stage" "build/keyboard-statistics-$version-$arch.dmg"
