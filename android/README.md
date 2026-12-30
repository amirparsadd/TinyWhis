# TinyWhis for Android

This preview runs on ARM64 phones with Android 13 or later. It adds a floating microphone to your existing keyboard. TinyASR and the English and Persian models are bundled in the APK.

## Set up

1. Open TinyWhis and allow microphone access.
2. Tap **Accessibility**, read the disclosure and open Android settings. Select **TinyWhis** and enable **Use TinyWhis**. If Android restricts a sideloaded app, review the source and build before allowing restricted settings under App info.
3. Return to TinyWhis. Choose automatic detection, English or Persian. Choose the side that keeps the mic clear of your app’s controls.
4. Open a text field in another app. Tap the blue mic above the keyboard and speak. Tap the square to insert the result at the cursor or **×** to discard. The recording ends automatically after one minute.

Closing the keyboard or switching editors cancels dictation. The floating mic switch pauses the overlay. To revoke access entirely, disable the service in Android Accessibility settings.

## Privacy and compatibility

Android grants the service broad access to window content and editor actions. TinyWhis checks keyboard window bounds and input type, skips password and non-text fields, and commits the transcript through Android’s accessibility input connection. It never uses the clipboard. It requests no network permission. Audio and transcripts are processed in memory without a history. The receiving app controls what happens to inserted text.

Text insertion replaces a selection. Editors with custom input connections may ignore the insertion, and floating or split keyboards may report unusual bounds. Speak one language per recording. Short phrases may be easier with a fixed language. This preview does not include desktop dictation commands or dictionary settings.

## Build and test

Use macOS or Linux, JDK 17, Python 3.11+, curl, zip, stable Rust and the Android SDK. Set `ANDROID_HOME` to the SDK root. Install SDK Platform 35, Build Tools 35.0.0, Platform Tools and NDK 27.2.12479018. Set `ANDROID_NDK_HOME` if using a separate NDK.

From the repository root run

```sh
rustup target add aarch64-linux-android
bash android/build.sh
cargo test --release --locked --manifest-path android/native/Cargo.toml
"$ANDROID_HOME/platform-tools/adb" install -r build/android/TinyWhis.apk
```

The build verifies and prepares the same pinned upstream source and models as the desktop project. It signs the preview APK with the local Android debug key. Builds signed with different keys cannot update each other in place.

On an ARM64 emulator, enable the on-screen keyboard and follow setup. Test insertion in Settings search, dismiss the keyboard during a recording, switch fields, and verify a password field never gets a mic. The Rust test exercises both repository audio fixtures with automatic and fixed language choices and checks silence.

See [distribution notices](../NOTICE.md) and [GPL-3.0-or-later](../LICENSE).

## Release signing

Download `TinyWhis-Android-arm64.apk` from [Releases](https://github.com/amirparsadd/TinyWhis/releases). If you installed an earlier debug build, uninstall it once before installing the release build. This clears the app’s settings. Future release builds use the same signing identity.

The APK version follows the root Cargo version. The numeric version code is major × 1,000,000 + minor × 1,000 + patch. Increment the version before publishing an update.

CI builds an unsigned APK and runs the native tests. A separate job on main or release tags signs it using the `android-release` environment secrets `ANDROID_KEYSTORE_BASE64` and `ANDROID_KEYSTORE_PASSWORD`. The signing script checks the certificate fingerprint before uploading the artifact. Keep an encrypted backup of the PKCS12 keystore and retain its password separately. Losing this key prevents in-place upgrades.

Verify a download with Android Build Tools using `apksigner verify --print-certs TinyWhis-Android-arm64.apk`. The signer SHA-256 digest is `244898c48dc40568851de21ded4b12640f14fee56fba62888356a7b77dcfe89c`.
