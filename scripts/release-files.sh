#!/usr/bin/env bash
# Run in the directory downloaded from Actions, before attestation or publication.
set -euo pipefail
files=(TinyWhis-macOS.dmg TinyWhis-Windows.exe TinyWhis-Linux.deb TinyWhis-Android-arm64.apk)
for file in "${files[@]}"; do test -s "$file" && test -f "$file" || exit 1; done
test "$(find . -mindepth 1 -maxdepth 1 | wc -l)" -eq "${#files[@]}"
test "$(head -c 2 TinyWhis-Windows.exe)" = MZ
test "$(dpkg-deb --field TinyWhis-Linux.deb Package)" = tinywhis
unzip -tq TinyWhis-Android-arm64.apk
sha256sum "${files[@]}" > SHA256SUMS
sha256sum --check SHA256SUMS
