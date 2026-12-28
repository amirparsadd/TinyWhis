#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
zip=build/TinyWhis-Mini-macOS.zip
test "$(stat -f %z "$zip")" -lt 500000
stage=$(mktemp -d "$PWD/build/check-mini.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto -x -k "$zip" "$stage"
app="$stage/TinyWhis Mini.app"
codesign --verify --deep --strict "$app"
test "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" = org.tinywhis.mini
plutil -extract NSSpeechRecognitionUsageDescription raw "$app/Contents/Info.plist"
test ! -e "$app/Contents/Resources/models"
test ! -e "$app/Contents/Resources/engine"
cp tests/mini.swift "$stage/main.swift"
sources=()
for f in macos/*.swift; do
  if [[ "$f" != macos/main.swift ]]; then sources+=("$f"); fi
done
swiftc -D MINI "${sources[@]}" "$stage/main.swift" -o "$stage/checks"
"$stage/checks"
