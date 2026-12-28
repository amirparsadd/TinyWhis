# TinyWhis

TinyWhis turns speech into text in the focused field. The Rust engine runs locally with TinyASR and includes English and Persian. The native app requires macOS 14 or later. Windows and Linux X11 support is experimental.

[Website](https://amirparsadd.github.io/TinyWhis/) · [Preview downloads](https://github.com/amirparsadd/TinyWhis/releases) · [CI](https://github.com/amirparsadd/TinyWhis/actions/workflows/ci.yml)

The Mac preview targets Apple silicon on macOS 14+. Compare the ZIP with SHA256SUMS before extracting it. Move TinyWhis to Applications. This build is locally signed and not notarized, so macOS may block it. You can also build locally using the steps below.

## TinyWhis Mini for macOS

Mini uses Apple Speech with on-device recognition required. It bundles no speech models. macOS may need to download language data. Choose a supported spoken language under Languages. For Persian dictation, automatic language detection, Whisper or Ollama, use the full app.

With Xcode and its command line tools installed, run `bash macos/mini.sh` from the repository root. This produces `build/TinyWhis-Mini-macOS.zip` without the Rust or model preparation steps. Run `bash tests/mini.sh` to check the archive and speech configuration.

Quit the full app before starting Mini so only one app handles the dictation key. Mini keeps separate preferences and dictionaries. Allow Speech Recognition, Microphone and Accessibility for Mini.

## Build and run

From the repository root, use stable Rust with Cargo (2024 edition), Python 3 and curl. Prepare the pinned sources and bundled models before running Cargo. The first build needs internet access.

```sh
python3 prepare.py
```

### macOS

Install Xcode, its command line tools and CMake. Build the app, then install and open it.

```sh
bash macos/build.sh
ditto build/TinyWhis.app /Applications/TinyWhis.app
open /Applications/TinyWhis.app
```

The build signs the app locally without notarization. Keep the generated signing key in `~/Library/Application Support/TinyWhisBuild/local.pem` private and reuse it to preserve permissions across builds. To use an existing signing identity, set `TINYWHIS_SIGN_IDENTITY`.

### Windows and Linux X11

From the extracted folder, run `desktop\setup-windows.cmd` with Python 3.12 on Windows or `bash desktop/setup-linux.sh` on Ubuntu. The scripts install the audio, accessibility and UI dependencies and print the launch command. Linux requires X11 and uses sudo to install system packages.

```sh
cargo build --release --locked --all-features
python3 desktop/app.py
```

On Windows, use `python` if that is your Python 3 launcher. If you extracted a portable release, use the launch command printed by setup. The worker and models are included.

## Dictate

Focus an editable field. Press Escape to cancel a recording.

- **macOS** — Grant Microphone and Accessibility access. Tap Fn to start and tap again to finish, or hold Fn for at least 0.35 seconds and release to finish. Change the shortcut in Settings → Dictation key. Choose how it works under Activation. TinyWhis follows the system appearance automatically. Closing the window keeps the app in the menu bar.
- **Windows and Linux** — Hold F8 while speaking and release to insert the result. If insertion fails, copy the text from the recovery dialog.

On macOS, choose a spoken language in Settings or let TinyWhis detect it from installed packs. Download additional packs under Languages. Use Dictionary for preferred spellings and Snippets for phrases that expand when they match the entire recording.

Try saying “new paragraph” after a pause or “heart emoji” for ❤️. Emoji names are matched offline. Say “ایموجی قلب” for ❤️. English names work across languages. Localized labels come from Unicode CLDR 49.1, with partial coverage for Kurdish and Tatar. Language coverage and symbol rendering depend on the catalog and system fonts.

## Optional AI models

Built-in recognition and formatting work offline without a separate service.

- **Whisper on macOS** — Choose a model in Settings → Model providers. After the weights download, the bundled decoder transcribes audio locally when recording ends.
- **Ollama** — Use it for punctuation and paragraph breaks. On macOS, choose a model under Model providers. On Windows or Linux, start Ollama locally and select the model in the client to download or reuse it. The default service port is 11434. TinyWhis checks that formatting preserves the words and falls back to built-in formatting if the service fails.

## Privacy

TinyWhis does not save raw recordings or a transcript history. Model downloads contact external hosts. Optional local services receive audio for transcription or text for formatting. Services you configure have their own storage and network policies.

- macOS stores dictionary entries, snippets and usage totals in `~/Library/Application Support/TinyWhis`. The portable dictionary is in `~/.tinywhis/dictionary.txt`. Saved vocabulary is plain text.
- On macOS, dictionary suggestions can inspect recent edits in the same accessible field. Disable suggestions in Advanced.
- Some macOS editors require a temporary clipboard paste. Clipboard managers may retain the text, including live drafts.

## Testing

After preparation, run `bash tests/run.sh` from the repository root. It checks Rust formatting, runs Clippy and Rust tests, and compiles the Python sources. On macOS it also builds the app and runs native and engine checks using system voices and FFmpeg. Install FFmpeg first.

For Rust tests alone, run `cargo test --locked --all-features`.

## Limitations

- macOS recordings stop after five minutes. If insertion fails, check the field for partial text before retrying with Control–Option–V within five minutes. Editing a live draft or switching fields can leave provisional text behind.
- In recognized macOS terminals, TinyWhis inserts one line and leaves Return to you. Review commands before running them.
- The portable client needs a 16 kHz microphone input and accessible controls. Global shortcuts and text insertion vary by desktop and editor. Wayland support is unverified.

## License

[GPL-3.0-or-later](LICENSE). See [distribution notices](NOTICE.md) for bundled models, libraries and data.

## Recording and recovery

On Mac, use Control–Option–L for a single literal recording, Control–Option–P to pause or resume and Control–Option–R to expand or collapse the preview. Esc closes an expanded preview first. The five-minute wall clock continues while paused. Choose Advanced to clear or disable usage totals and opt into spelling suggestions. In Settings, disable clipboard insertion or list application bundle IDs for literal dictation. Import replaces one library after confirmation. Restore backup reverses the last change.

In Windows and Linux recording preferences, choose an input device, function key and spoken language. Record for review keeps the result out of the focused field.

Automatic detection can flag an uncertain language or a short English/Persian switch for review. This is not a word accuracy score. For longer mixed recordings, dictate one language at a time.

See the [verification and release checklist](scripts/release-checklist.md).
