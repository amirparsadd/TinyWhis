## What changed in 0.1.4

- Pause and resume dictation, review recordings at the time limit and dictate literal phrases. Short English/Persian switches separated by a clear pause can now go to review.
- Mac users can disable clipboard insertion, import and restore libraries, manage usage totals and review spelling suggestions privately. Failed model setup keeps the previous choice.
- Windows checks the selection before typing. Both portable apps add microphone and language settings, download controls, an elapsed timer and timeout recovery.
- Verify build provenance with `gh attestation verify TinyWhis-macOS.zip --repo amirparsadd/TinyWhis --source-ref refs/tags/v0.1.4`. Substitute the Windows or Linux filename as needed.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Unzip, move TinyWhis to Applications, then open it. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the archive before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Windows x64 and Linux x64 (X11)** — Experimental archives include the worker, Python client and models. Install the [runtime dependencies](https://github.com/amirparsadd/TinyWhis#windows-and-linux-x11) first. Hold F8 to dictate. CI exercises extracted packages using synthetic input. Real microphone and editor compatibility still needs manual verification.

Review the destination before retrying an interrupted insertion. Live drafts can remain after a focus change. Some editors use the clipboard, where clipboard managers may retain dictation.

Compare your ZIP with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
