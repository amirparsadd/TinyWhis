## What changed in 0.1.2

- The Mac app follows system light and dark appearance, including the overlay and editor sheets. Its window resizes and the waveform respects Reduce Motion.
- Search your dictionary and snippets, select a spoken language from Languages, and find recording controls at the top of Settings.
- Recover interrupted insertions with Copy. Windows and Linux now finish at the five-minute limit and use native widget colors.
- Snippets with ambiguous punctuation are checked on save. Existing triggers prefer an exact match.

Offline English and Persian dictation, spoken punctuation, emoji names and a personal dictionary. The Mac app also includes snippets, extra language packs and optional local Whisper and Ollama integration.

- **Mac with Apple silicon, macOS 14+** — Unzip, move TinyWhis to Applications, then open it. This preview is locally signed and **not Apple-notarized**. macOS may block it. Verify the archive before opening or build from source. Allow Microphone and Accessibility, focus a text field and hold Fn while speaking.
- **Windows x64 and Linux x64 (X11)** — Experimental archives include the worker, Python client and models. Install the [runtime dependencies](https://github.com/amirparsadd/TinyWhis#windows-and-linux-x11) first. Hold F8 to dictate. These clients have not been tested end to end on their native desktops.

Review the destination before retrying an interrupted insertion. Live drafts can remain after a focus change. Some editors use the clipboard, where clipboard managers may retain dictation.

Compare your ZIP with SHA256SUMS using `shasum -a 256` on macOS, `sha256sum` on Linux or `Get-FileHash` in PowerShell. Source and build instructions are included under this tag. GPL-3.0-or-later.
