#!/bin/bash
set -euo pipefail
app=$1
identity=${TINYWHIS_SIGN_IDENTITY:-}
if [[ -z "$identity" ]]; then
  # A local signing key keeps the designated requirement stable across rebuilds.
  # Use a pinned signer without importing a certificate into the user's keychain.
  version=0.29.0
  signer="build/tools/rcodesign-$version-$(uname -m)"
  if [[ ! -x "$signer" ]]; then
    case "$(uname -m)" in
      arm64) arch=aarch64; sha=d1a532150adaf90048260d76359261aa716abafc45c53c5dc18845029184334a ;;
      x86_64) arch=x86_64; sha=14ef11bedd51a8d95eafd767939ae96d5900e5a61511bef75bb21db6e7c74140 ;;
      *) echo "Unsupported Mac architecture" >&2; exit 1 ;;
    esac
    mkdir -p build/tools
    archive="apple-codesign-$version-$arch-apple-darwin"
    curl -fsSL --retry 3 "https://github.com/indygreg/apple-platform-rs/releases/download/apple-codesign/$version/$archive.tar.gz" -o "$signer.tar.gz"
    echo "$sha  $signer.tar.gz" | shasum -a 256 -c -
    tar -xOzf "$signer.tar.gz" "$archive/rcodesign" > "$signer"
    chmod 755 "$signer"
  fi
  umask 077
  dir="$HOME/Library/Application Support/TinyWhisBuild"
  mkdir -p "$dir"
  tmp=$(mktemp -d "$dir/sign.XXXXXXXX")
  trap 'rm -rf "$tmp"' EXIT
  if [[ ! -e "$dir/local.pem" ]]; then
    cat > "$tmp/config" <<'CONFIG'
[req]
distinguished_name=subject
prompt=no
x509_extensions=extensions
[subject]
CN=TinyWhis Local Development
[extensions]
basicConstraints=critical,CA:FALSE
keyUsage=critical,digitalSignature
extendedKeyUsage=critical,codeSigning
CONFIG
    /usr/bin/openssl req -config "$tmp/config" -x509 -sha256 -newkey rsa:2048 -nodes \
      -days 3650 -keyout "$tmp/key" -out "$tmp/cert" 2>/dev/null
    cat "$tmp/key" "$tmp/cert" > "$tmp/local.pem"
    mv -n "$tmp/local.pem" "$dir/local.pem"
  fi
  "$signer" sign --pem-file "$dir/local.pem" --timestamp-url none "$app"
else
  codesign --force --sign "$identity" "$app"
fi
codesign --verify --strict "$app"
