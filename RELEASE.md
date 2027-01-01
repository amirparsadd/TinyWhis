## What changed in 0.1.10

- Persian dictation now writes ordinary numbers with Persian digits, including mixed forms such as «۲۰ و سه» → «۲۳». Recognized phone numbers use Latin digits so you can dial them.
- TinyWhis preserves Persian half-spaces and restores missing ones in common verbs and suffixes, including «می‌خوابم» and «کتاب‌ها».
- Both improvements work offline on desktop and Android. The speech model is unchanged.
- Verify build provenance with `gh attestation verify TinyWhis-macOS.zip --repo amirparsadd/TinyWhis --source-ref refs/tags/v0.1.10`. Substitute the Windows or Linux filename as needed.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Unzip, move TinyWhis to Applications, then open it. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the archive before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Android 13+ ARM64** — Install `TinyWhis-Android-arm64.apk`, allow microphone access and enable TinyWhis in Accessibility. Tap the floating mic above your keyboard. Uninstall any earlier debug build first.
- **Windows x64 and Linux x64 (X11)** — Experimental archives include the worker, Python client and models. Install the [runtime dependencies](https://github.com/amirparsadd/TinyWhis#windows-and-linux-x11) first. Hold F8 to dictate. CI exercises extracted packages using synthetic input. Real microphone and editor compatibility still needs manual verification.

If no field is focused, the transcript is stored on the clipboard so you can paste it later. Some editors also use the clipboard for insertion, where clipboard managers may retain dictation.

Compare your ZIP or APK with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
