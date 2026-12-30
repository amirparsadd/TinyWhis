#!/usr/bin/env bash
# Build the arm64 preview with the standalone Android SDK and Rust.
set -euo pipefail
cd "$(dirname "$0")/.."
sdk="${ANDROID_HOME:?Set ANDROID_HOME to your Android SDK}"
ndk="${ANDROID_NDK_HOME:-$sdk/ndk/27.2.12479018}"
host="$(uname -s | tr '[:upper:]' '[:lower:]')-x86_64"
cc="$ndk/toolchains/llvm/prebuilt/$host/bin/aarch64-linux-android33-clang"
tools="$sdk/build-tools/35.0.0"
platform="$sdk/platforms/android-35/android.jar"
out="$PWD/build/android"
mkdir -p "$out"
tmp="$(mktemp -d "$out/tmp.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/{classes,lib/arm64-v8a,assets}
version="$(python3 -c 'import tomllib; print(tomllib.load(open("Cargo.toml","rb"))["package"]["version"])')"
[[ "$version" =~ ^([0-9]+)\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || exit 1
code=$((BASH_REMATCH[1] * 1000000 + BASH_REMATCH[2] * 1000 + BASH_REMATCH[3]))
python3 prepare.py
cargo build --manifest-path android/native/Cargo.toml --release --locked --target aarch64-linux-android
"$cc" -shared -fPIC -O2 -Wl,-z,max-page-size=16384,--exclude-libs,ALL,--no-undefined -s \
    android/native/bridge.c android/native/target/aarch64-linux-android/release/libtinywhis_android.a \
    -lm -ldl -llog -o "$tmp/lib/arm64-v8a/libtinywhis.so"
cp LICENSE SILERO-LICENSE NOTICE.md "$tmp/assets/"
"$tools/aapt2" compile --dir android/res -o "$tmp/res.zip"
"$tools/aapt2" link --version-name "$version" --version-code "$code" -I "$platform" --manifest android/AndroidManifest.xml \
    -A "$tmp/assets" -o "$tmp/app.apk" "$tmp/res.zip"
javac -encoding UTF-8 -source 17 -target 17 -classpath "$platform" -d "$tmp/classes" android/src/*.java
"$tools/d8" --min-api 33 --lib "$platform" --output "$tmp" "$tmp"/classes/app/tinywhis/*.class
(cd "$tmp" && zip -q app.apk classes.dex lib/arm64-v8a/libtinywhis.so)
"$tools/zipalign" -f -P 16 4 "$tmp/app.apk" "$tmp/aligned.apk"
if [[ "${1:-}" == --unsigned ]]; then
    mv "$tmp/aligned.apk" "$out/unsigned.apk"
    exit 0
fi
key="$HOME/.android/debug.keystore"
if [[ ! -f "$key" ]]; then
    mkdir -p "$HOME/.android"
    keytool -genkeypair -keystore "$key" -storepass android -keypass android \
        -alias androiddebugkey -keyalg RSA -validity 10000 -dname "CN=Android Debug"
fi
apk="$out/TinyWhis.apk"
"$tools/apksigner" sign --ks "$key" --ks-key-alias androiddebugkey --ks-pass pass:android --out "$apk" "$tmp/aligned.apk"
"$tools/apksigner" verify "$apk"
echo "$apk"
