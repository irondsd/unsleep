#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

mkdir -p build
stage=$(mktemp -d "$PWD/build/.unsleep.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Unsleep.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"

export MACOSX_DEPLOYMENT_TARGET=13.0
xcrun swiftc -O -module-cache-path "$PWD/build/module-cache" Sources/*.swift -o "$app/Contents/MacOS/Unsleep"
xcrun swiftc -module-cache-path "$PWD/build/module-cache" Sources/UnsleepMark.swift Tools/MakeIcon.swift -o "$stage/make-icon"
"$stage/make-icon" "$stage/Unsleep.iconset"
xcrun iconutil -c icns -o "$app/Contents/Resources/Unsleep.icns" "$stage/Unsleep.iconset"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"

rm -rf build/Unsleep.app
mv "$app" build/Unsleep.app
printf 'Built %s/build/Unsleep.app\n' "$PWD"
