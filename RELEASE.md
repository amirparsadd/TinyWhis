## Desktop installers

- This preview includes a Mac disk image and Windows and Ubuntu installers. All three include the English and Persian models.
- To verify provenance, set `TAG` to this release's tag and run `gh attestation verify TinyWhis-macOS.dmg --repo amirparsadd/TinyWhis --source-ref refs/tags/$TAG`. Substitute your download's filename as needed.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Open `TinyWhis-macOS.dmg`, drag TinyWhis to Applications and open it from there. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the download before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Android 13+ ARM64** — Install `TinyWhis-Android-arm64.apk`, allow microphone access and enable TinyWhis in Accessibility. Tap the floating mic above your keyboard. Uninstall any earlier debug build first.
- **Windows x64** — Run `TinyWhis-Windows.exe`, then open TinyWhis from Start. Python is bundled. The installer is unsigned.
- **Ubuntu 24.04 x64 (X11)** — Open `TinyWhis-Linux.deb` in the package installer or run `sudo apt install ./TinyWhis-Linux.deb`. Launch TinyWhis from the application menu.

Windows and Linux support is experimental. Hold F8 to dictate.

If no field is focused, the transcript is stored on the clipboard so you can paste it later. Some editors also use the clipboard for insertion, where clipboard managers may retain dictation.

Compare your download with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
