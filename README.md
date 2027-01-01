# TinyWhis

TinyWhis turns speech into text in the focused field. The Rust engine runs locally with TinyASR and includes English and Persian. The Mac app requires macOS 14 or later. Windows and Linux X11 support is experimental.

[Website](https://amirparsadd.github.io/TinyWhis/) · [Preview downloads](https://github.com/amirparsadd/TinyWhis/releases) · [CI](https://github.com/amirparsadd/TinyWhis/actions/workflows/ci.yml)

## Desktop downloads

The next preview will offer one installer per platform. The current [v0.1.10 downloads and setup instructions](https://github.com/amirparsadd/TinyWhis/tree/v0.1.10#build-and-run) still use desktop ZIPs.

- **Mac, Apple silicon, macOS 14+** — Open `TinyWhis-macOS.dmg`, drag TinyWhis to Applications, then launch it from there. Locally signed previews lack Apple notarization and macOS may block them.
- **Windows x64** — Run `TinyWhis-Windows.exe` and launch TinyWhis from Start. The installer includes a private Python runtime and the client dependencies.
- **Ubuntu 24.04 x64, X11** — Open `TinyWhis-Linux.deb` in the package installer or run `sudo apt install ./TinyWhis-Linux.deb` from the download folder. Ubuntu installs the required system packages. Launch TinyWhis from the application menu or run `tinywhis`.

Compare your download with SHA256SUMS before installing. The built-in English and Persian models are included.

## Android preview

[Set up or build TinyWhis for Android](android/README.md) on ARM64 devices with Android 13 or later. A floating mic appears above your existing keyboard. Dictate in English or Persian offline and insert text directly at the cursor.

## Smaller Mac updates

After building the Mac app, run `bash macos/update.sh` to create `build/TinyWhis-Update-macOS.zip`. For an existing installation with matching models, unzip the update and run `Build TinyWhis.command`. It copies the four models from `/Applications/TinyWhis.app` and verifies the reconstructed app’s signature before placing it in the update folder. Quit TinyWhis and move the resulting app into Applications. For a first install or a model change, use the complete download.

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

For a source build, run `cargo build --release --locked --all-features` after preparation. From the repository root, install the client dependencies once, then launch using the virtual environment.

**Windows x64** with Python 3.12, in Command Prompt

```bat
desktop\setup-windows.cmd
.venv\Scripts\python.exe desktop\app.py
```

**Ubuntu x64** with X11. Setup uses sudo to install system packages.

```sh
bash desktop/setup-linux.sh
.venv/bin/python desktop/app.py
```

## Dictate

Focus an editable field. Press Escape to cancel a recording.

- **macOS** — Grant Microphone and Accessibility access. Tap Fn to start and tap again to finish, or hold Fn for at least 0.35 seconds and release to finish. Change the shortcut in Settings → Dictation key. Choose how it works under Activation. TinyWhis follows the system appearance automatically. Closing the window keeps the app in the menu bar.
- **Windows and Linux** — Hold F8 while speaking and release to insert the result. If insertion fails, copy the text from the recovery dialog.

On macOS, choose a spoken language in Settings or let TinyWhis detect it from installed packs. Download additional packs under Languages. Use Dictionary for preferred spellings and Snippets for phrases that expand when they match the entire recording.

When you dictate in Persian, TinyWhis writes numbers with Persian digits. For example, «بیست و سه» becomes «۲۳». Recognized phone numbers keep Latin digits. TinyWhis also fills in missing half-spaces in common forms such as «می‌خوابم» and «کتاب‌ها».

Try saying “new paragraph” after a pause or “heart emoji” for ❤️. Emoji names are matched offline. Say “ایموجی قلب” for ❤️. English names work across languages. Localized labels come from Unicode CLDR 49.1, with partial coverage for Kurdish and Tatar. Language coverage and symbol rendering depend on the catalog and system fonts.

## Recording and recovery

On Mac, use Control–Option–L for a single literal recording, Control–Option–P to pause or resume and Control–Option–R to expand or collapse the preview. Esc closes an expanded preview first. If no text field is focused when dictation ends, the transcript is stored in the clipboard; focus a field and press Command–Option–V (or Control–Option–V) to insert it. The five-minute wall clock continues while paused. Choose Advanced to clear or disable usage totals and opt into spelling suggestions. In Settings, disable clipboard insertion or list application bundle IDs for literal dictation. Import replaces one library after confirmation. Restore backup reverses the last change.

In Windows and Linux recording preferences, choose an input device, function key and spoken language. Record for review keeps the result out of the focused field.

Dictation inserts automatically even when language detection is uncertain or you switch between English and Persian. For longer mixed recordings, dictate one language at a time.

## Optional AI models

Built-in recognition and formatting work offline without a separate service.

- **Whisper on macOS** — Choose a model in Settings → Model providers. After the weights download, the bundled decoder transcribes audio locally when recording ends.
- **Ollama** — Use it for punctuation and paragraph breaks. On macOS, choose a model under Model providers. On Windows or Linux, start Ollama locally and select the model in the client to download or reuse it. The default service port is 11434. TinyWhis checks the model with `/api/show` before sending text and skips formatting if the service reports a remote model or cannot provide model details. TinyWhis checks that formatting preserves the words and falls back to built-in formatting if the service fails.

## Privacy

TinyWhis does not save raw recordings or a transcript history. Model downloads contact external hosts. Optional local services receive audio for transcription or text for formatting. Services you configure have their own storage and network policies.

- To place and verify text, TinyWhis reads the focused field locally. Windows can hold the full accessible document in memory to compare the text and selection before and after insertion. On Mac, TinyWhis reads nearby characters and can read the entire field if the editor cannot provide a requested range. This surrounding text is not included in model requests.
- The Mac practice field keeps its text until you clear it or quit. Closing the window leaves TinyWhis running.
- macOS stores dictionary entries, snippets and usage totals in `~/Library/Application Support/TinyWhis`. The portable dictionary is in `~/.tinywhis/dictionary.txt`. Saved vocabulary and Mac library backups are plain text. Removing an entry can leave a copy in the previous backup.
- After an unconfirmed insertion, the Mac app quietly keeps the transcript in the Dictation screen for up to five minutes. The portable client displays a recovery dialog until you copy or discard the text.
- On macOS, opt-in dictionary suggestions inspect recent edits in the same accessible field. Pending suggestions can remain in memory until you quit.
- Some macOS editors require a temporary clipboard paste. Clipboard managers may retain the text, including live drafts.

## Testing

After preparation, run `bash tests/run.sh` from the repository root. It checks Rust formatting, runs Clippy and Rust tests, and compiles the Python sources. On macOS it also builds the app and runs native and engine checks using system voices and FFmpeg. Install FFmpeg first.

For Rust tests alone, run `cargo test --locked --all-features`.

## Limitations

- macOS recordings stop after five minutes. If insertion fails, check the field for partial text before retrying with Control–Option–V within five minutes. Editing a live draft or switching fields can leave provisional text behind.
- In recognized macOS terminals, TinyWhis inserts one line and leaves Return to you. Review commands before running them.
- The portable client resamples the microphone’s default rate to 16 kHz and requires accessible controls. At five minutes it opens the result for review. Global shortcuts and text insertion vary by desktop and editor. Wayland support is unverified.

See the [verification and release checklist](scripts/release-checklist.md).

## License

[GPL-3.0-or-later](LICENSE). See [distribution notices](NOTICE.md) for bundled models, libraries and data.
