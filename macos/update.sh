#!/bin/bash
# Package the signed app without retransmitting unchanged models.
set -euo pipefail
cd "$(dirname "$0")/../build"
codesign --verify --deep --strict TinyWhis.app
stage=$(mktemp -d "$PWD/update.XXXXXX")
trap 'rm -rf "$stage"' EXIT
dir="$stage/TinyWhis Update"
mkdir "$dir"
COPYFILE_DISABLE=1 tar --exclude='TinyWhis.app/Contents/Resources/models' -cf "$dir/app.tar" TinyWhis.app
cp ../macos/rebuild.command "$dir/Build TinyWhis.command"
chmod +x "$dir/Build TinyWhis.command"
ditto -c -k --norsrc --keepParent "$dir" "$stage/update.zip"
mv "$stage/update.zip" TinyWhis-Update-macOS.zip
