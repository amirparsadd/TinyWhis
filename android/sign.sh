#!/usr/bin/env bash
# Sign only a previously built APK. Never pass signing secrets to build tools.
set -euo pipefail
umask 077
input="${1:?Expected unsigned APK}"
output="${2:?Expected signed APK path}"
tools="${ANDROID_HOME:?}/build-tools/35.0.0"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
: "${ANDROID_KEYSTORE_PASSWORD:?Missing signing password}"
if [[ -n "${ANDROID_KEYSTORE_BASE64:-}" ]]; then
    printf '%s' "$ANDROID_KEYSTORE_BASE64" | base64 --decode > "$tmp/release.p12"
    unset ANDROID_KEYSTORE_BASE64
    ANDROID_KEYSTORE="$tmp/release.p12"
fi
"$tools/apksigner" sign --ks "${ANDROID_KEYSTORE:?Missing signing key}" \
    --ks-key-alias tinywhis --ks-pass env:ANDROID_KEYSTORE_PASSWORD \
    --v4-signing-enabled false --out "$tmp/signed.apk" "$input"
unset ANDROID_KEYSTORE_PASSWORD
"$tools/apksigner" verify --print-certs "$tmp/signed.apk" > "$tmp/cert"
grep -Fx 'Signer #1 certificate SHA-256 digest: 244898c48dc40568851de21ded4b12640f14fee56fba62888356a7b77dcfe89c' "$tmp/cert"
"$tools/zipalign" -c -P 16 4 "$tmp/signed.apk"
mv "$tmp/signed.apk" "$output"
chmod 644 "$output"
