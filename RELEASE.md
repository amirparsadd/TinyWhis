## What changed in 0.1.9

- If no text field is focused when dictation ends, TinyWhis copies the transcript to the clipboard and tells you to focus a field and press Command–Option–V (Control–Option–V also works) to insert it. It no longer tells you to check the input field or “couldn’t confirm insertion”.
- Removed the extra “TinyWhis spellings” button from the Dictionary page.
- Automatic language detection skips cached packs that fail verification and tries the same recording with the remaining languages. You can still repair a pack in Languages.
- On Mac, pressing Stop no longer shows a precautionary retry warning. TinyWhis checks whether the final draft is already in the field, even when the cursor has moved or the editor confirmed a paste late.
- Verify build provenance with `gh attestation verify TinyWhis-macOS.zip --repo amirparsadd/TinyWhis --source-ref refs/tags/v0.1.9`. Substitute the Windows or Linux filename as needed.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Unzip, move TinyWhis to Applications, then open it. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the archive before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Android 13+ ARM64** — Install `TinyWhis-Android-arm64.apk`, allow microphone access and enable TinyWhis in Accessibility. Tap the floating mic above your keyboard. Uninstall any earlier debug build first.
- **Windows x64 and Linux x64 (X11)** — Experimental archives include the worker, Python client and models. Install the [runtime dependencies](https://github.com/amirparsadd/TinyWhis#windows-and-linux-x11) first. Hold F8 to dictate. CI exercises extracted packages using synthetic input. Real microphone and editor compatibility still needs manual verification.

If no field is focused, the transcript is stored on the clipboard so you can paste it later. Some editors also use the clipboard for insertion, where clipboard managers may retain dictation.

Compare your ZIP or APK with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
