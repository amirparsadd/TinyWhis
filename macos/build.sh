#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
cargo build --locked --release --features local-providers
mkdir -p build
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/TinyWhis.app"
d=$app/Contents
mkdir -p "$d/MacOS" "$d/Resources/models"
cp macos/Info.plist "$d/"
cp -R macos/*.lproj "$d/Resources/"
cp target/release/tinywhis "$d/Resources/engine"
bash macos/whisper.sh "$d/Resources"
cp design/tinywhis.svg "$d/Resources/mark.svg"
cp src/packs.json "$d/Resources/"
cp design/wordmark.svg LICENSE "$d/Resources/"
cp NOTICE.md SILERO-LICENSE UNICODE-LICENSE PHONE-LICENSE EMOJIBASE-LICENSE "$d/Resources/"
cp vendor/upstream/models/{en-fa.tzf,silero_vad.onnx,tinypar.tpar,tinylid.bin} "$d/Resources/models/"
mkdir -p build/TinyWhis.iconset
swift - <macos/icon.swift.in
iconutil -c icns build/TinyWhis.iconset -o "$d/Resources/TinyWhis.icns"
swiftc -target "$(uname -m)-apple-macosx14.0" -Osize -whole-module-optimization -Xlinker -dead_strip macos/*.swift -o "$d/MacOS/TinyWhis"
strip -x "$d/MacOS/TinyWhis"
codesign --force --sign - "$d/Resources/engine"
bash macos/sign.sh "$app"
# Publish only fully signed files, leaving the last good build intact on failure.
if [[ -d build/TinyWhis.app ]]; then mv build/TinyWhis.app "$stage/previous.app"; fi
mv "$app" build/TinyWhis.app
