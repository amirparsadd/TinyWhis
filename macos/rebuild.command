#!/bin/bash
# Reconstruct the original signed bundle next to this script, without launching it.
set -euo pipefail
cd "$(dirname "$0")"
sourceApp="${1:-/Applications/TinyWhis.app}"
if [[ -e TinyWhis.app ]]; then
  echo 'Move the previously built TinyWhis.app out of this folder first.' >&2
  exit 1
fi
stage=$(mktemp -d "$PWD/assemble.XXXXXX")
trap 'rm -rf "$stage"' EXIT
tar -xf app.tar -C "$stage"
app="$stage/TinyWhis.app"
models="$app/Contents/Resources/models"
mkdir "$models"
for file in en-fa.tzf silero_vad.onnx tinypar.tpar tinylid.bin; do
  cp "$sourceApp/Contents/Resources/models/$file" "$models/"
done
if ! codesign --verify --strict --deep "$app"; then
  echo 'The update or speech models do not match. Use the complete TinyWhis download.' >&2
  exit 1
fi
mv "$app" .
echo 'TinyWhis.app is ready in this folder. Quit TinyWhis and move the new app into Applications.'
