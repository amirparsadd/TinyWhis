#!/bin/bash
# Called only by the tag workflow on an ephemeral Mac runner.
set -euo pipefail
app=build/TinyWhis.app
dir=$(mktemp -d)
keychain="$dir/release.keychain-db"
password=$(openssl rand -hex 24)
trap 'security delete-keychain "$keychain" || true; rm -rf "$dir"' EXIT
umask 077
printf %s "$DEVELOPER_ID_P12" | base64 -D > "$dir/id.p12"
printf %s "$NOTARY_KEY" > "$dir/AuthKey.p8"
security create-keychain -p "$password" "$keychain"
security unlock-keychain -p "$password" "$keychain"
security import "$dir/id.p12" -k "$keychain" -P "$P12_PASSWORD" -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain"
security list-keychains -d user -s "$keychain"
for path in "$app/Contents/Resources/engine" "$app/Contents/Resources/whisper-cli" "$app"; do
  codesign --force --timestamp --options runtime --sign "$DEVELOPER_ID" "$path"
done
ditto -c -k --keepParent "$app" "$dir/app.zip"
xcrun notarytool submit "$dir/app.zip" --key "$dir/AuthKey.p8" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute "$app"

# Ship a signed, stapled disk image with a separately stapled app inside.
bash scripts/dmg.sh
image=build/TinyWhis-macOS.dmg
codesign --force --timestamp --sign "$DEVELOPER_ID" "$image"
xcrun notarytool submit "$image" --key "$dir/AuthKey.p8" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER" --wait
xcrun stapler staple "$image"
xcrun stapler validate "$image"
