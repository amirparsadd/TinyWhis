## What changed in 0.1.6

- TinyWhis now inserts dictation even when language detection is uncertain or you switch between English and Persian. You no longer have to confirm the spoken language first.
- On Mac, reaching the five-minute recording limit now inserts the transcript automatically.
- Windows and Linux still offer Record for review. If insertion fails, you can still recover your text.
- Verify build provenance with `gh attestation verify TinyWhis-macOS.zip --repo amirparsadd/TinyWhis --source-ref refs/tags/v0.1.6`. Substitute the Windows or Linux filename as needed.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Unzip, move TinyWhis to Applications, then open it. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the archive before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Windows x64 and Linux x64 (X11)** — Experimental archives include the worker, Python client and models. Install the [runtime dependencies](https://github.com/amirparsadd/TinyWhis#windows-and-linux-x11) first. Hold F8 to dictate. CI exercises extracted packages using synthetic input. Real microphone and editor compatibility still needs manual verification.

Review the destination before retrying an interrupted insertion. Live drafts can remain after a focus change. Some editors use the clipboard, where clipboard managers may retain dictation.

Compare your ZIP with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
