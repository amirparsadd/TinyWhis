#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
stage=$(mktemp -d "$PWD/build/mini.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/TinyWhis Mini.app"
d="$app/Contents"
mkdir -p "$d/MacOS" "$d/Resources" "$stage/Mini.iconset"
cp macos/Info.plist "$d/"
plutil -replace CFBundleIdentifier -string org.tinywhis.mini "$d/Info.plist"
plutil -replace CFBundleName -string 'TinyWhis Mini' "$d/Info.plist"
plutil -insert NSSpeechRecognitionUsageDescription -string 'TinyWhis Mini uses Apple Speech to transcribe dictation on this Mac.' "$d/Info.plist"
cp -R macos/*.lproj "$d/Resources/"
cp design/tinywhis.svg "$d/Resources/mark.svg"
cp design/wordmark.svg LICENSE "$d/Resources/"
MINI_ICONS="$stage/Mini.iconset" swift - <macos/icon.swift.in
iconutil -c icns "$stage/Mini.iconset" -o "$d/Resources/TinyWhis.icns"
swiftc -D MINI -target "$(uname -m)-apple-macosx14.0" -Osize -whole-module-optimization -Xlinker -dead_strip macos/*.swift -o "$d/MacOS/TinyWhis"
strip -x "$d/MacOS/TinyWhis"
bash macos/sign.sh "$app"
ditto -c -k --norsrc --keepParent "$app" "$stage/Mini.zip"
mv "$stage/Mini.zip" build/TinyWhis-Mini-macOS.zip
