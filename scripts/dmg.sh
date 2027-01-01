#!/bin/bash
# Keep the signed bundle intact. Test the actual read-only image users mount.
set -euo pipefail
cd "$(dirname "$0")/.."
app=build/TinyWhis.app
image=build/TinyWhis-macOS.dmg
codesign --verify --deep --strict "$app"
stage=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/volume"
ditto "$app" "$stage/volume/TinyWhis.app"
ln -s /Applications "$stage/volume/Applications"
hdiutil create -quiet -volname TinyWhis -fs HFS+ -format UDZO \
    -srcfolder "$stage/volume" "$stage/TinyWhis.dmg"
hdiutil verify -quiet "$stage/TinyWhis.dmg"
hdiutil attach -quiet -readonly -nobrowse -mountpoint "$stage/mount" "$stage/TinyWhis.dmg"
trap 'hdiutil detach -quiet "$stage/mount" && rm -rf "$stage"' EXIT
codesign --verify --deep --strict "$stage/mount/TinyWhis.app"
test "$(readlink "$stage/mount/Applications")" = /Applications
mv "$stage/TinyWhis.dmg" "$image"
