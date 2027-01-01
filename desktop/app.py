"""Windows and Linux native widget client. Requires wxPython and sounddevice."""

import json
import locale
import os
import subprocess
import tempfile
import time
from array import array
from pathlib import Path
from queue import Full, Queue
from threading import Event, Thread

import controls
import numpy as np
import sounddevice as sd
import soxr
import wx
import wx.adv
import wx.lib.scrolledpanel as scrolled
import wx.svg
from pynput import keyboard

import local_models
import target
from translations import FA

root = Path(__file__).resolve().parents[1]
engine = root / "target/release" / ("tinywhis.exe" if os.name == "nt" else "tinywhis")
models = root / "vendor/upstream/models"
words = Path.home() / ".tinywhis" / "dictionary.txt"
words.parent.mkdir(mode=0o700, exist_ok=True)
if not words.exists():
    with words.open("x", encoding="utf8") as seed:
        seed.write("TinyWhis")


class Session:
    def __init__(self, callback, ai, device=None, flags=()):
        self.paused = False
        rate = int(sd.query_devices(device, "input")["default_samplerate"])
        self.resampler = soxr.ResampleStream(rate, 16000, 1, dtype="float32")
        self.callback = callback
        self.queue = Queue(100)
        self.stream = sd.RawInputStream(
            samplerate=rate,
            device=device,
            blocksize=rate // 25,
            channels=1,
            dtype="float32",
            callback=self.audio,
        )
        try:
            self.task = subprocess.Popen(
                [engine, models, words, *flags] + (["--local-ollama"] if ai else []),
                env=dict(os.environ, TINYWHIS_OLLAMA_MODEL=ai) if ai else None,
                creationflags=controls.WORKER_FLAGS,
                stdin=subprocess.PIPE,
                stdout=subprocess.PIPE,
            )
            self.stream.start()
        except Exception:
            self.stream.close()
            if hasattr(self, "task"):
                self.task.kill()
            raise
        Thread(target=self.write, daemon=True).start()
        Thread(target=self.read, daemon=True).start()

    def send(self, **msg):
        wx.CallAfter(self.callback, self, msg)

    def audio(self, data, frames, time, status):
        try:
            if self.paused:
                return
            if status:
                raise Full
            self.queue.put_nowait(bytes(data))
        except Full:
            self.send(error="Audio interrupted. Please try again.")
            raise sd.CallbackAbort from None

    def write(self):
        try:
            with self.task.stdin as pipe:
                for buf in iter(self.queue.get, None):
                    self.send(peak=max(map(abs, array("f", buf))))
                    buf = self.resampler.resample_chunk(
                        np.frombuffer(buf, dtype=np.float32)
                    ).tobytes()
                    pipe.write(buf)
                    pipe.flush()
                pipe.write(
                    self.resampler.resample_chunk(
                        np.empty(0, dtype=np.float32), last=True
                    ).tobytes()
                )
        except OSError:
            self.send(error="Decoder disconnected.")

    def read(self):
        try:
            for line in self.task.stdout:
                msg = json.loads(line)
                if not isinstance(msg, dict):
                    raise ValueError
                self.send(**msg)
                if "final" in msg or "error" in msg:
                    self.task.wait()
                    return
        except (ValueError, TypeError, OSError):
            self.task.kill()
        self.task.wait()
        self.send(error="Unable to decode. Check models and dictionary.")

    def stop(self, cancel):
        self.stream.close()
        if cancel and self.task.poll() is None:
            self.task.kill()
        try:
            self.queue.put_nowait(None)
        except Full:
            self.task.kill()
            self.send(error="Audio queue overflow.")


class Tray(wx.adv.TaskBarIcon):
    def __init__(self, window):
        super().__init__()
        self.window = window
        mark = wx.svg.SVGimage.CreateFromFile(str(root / "design/tinywhis.svg"))
        icon = wx.Icon()
        icon.CopyFromBitmap(mark.ConvertToScaledBitmap(wx.Size(32, 32)))
        self.idle = icon
        self.SetIcon(icon, "TinyWhis")
        self.Bind(wx.adv.EVT_TASKBAR_LEFT_UP, self.toggle)

    def visible(self):
        return self.window.IsShown() and not self.window.IsIconized()

    def toggle(self, event):
        if self.visible():
            self.window.Hide()
        else:
            self.window.Show()
            self.window.Iconize(False)
            self.window.Raise()

    def CreatePopupMenu(self):
        menu = wx.Menu()
        toggle = menu.Append(
            wx.ID_ANY,
            self.window.tr("Hide TinyWhis" if self.visible() else "Show TinyWhis"),
        )
        menu.Bind(wx.EVT_MENU, self.toggle, toggle)
        menu.AppendSeparator()
        quit_item = menu.Append(wx.ID_EXIT, self.window.tr("Quit TinyWhis"))
        menu.Bind(
            wx.EVT_MENU, lambda event: wx.CallAfter(self.window.Close, True), quit_item
        )
        return menu


class Window(wx.Frame):
    session = None
    recording = False

    def __init__(self):
        super().__init__(None, title="TinyWhis")
        self.panel = panel = scrolled.ScrolledPanel(self)
        self.labels = {}
        self.closed = False
        self.active_model = None
        self.installed = []
        self.notice = ""
        self.settings = wx.Config("TinyWhis")
        self.hotkey = self.settings.Read("Hotkey", "F8")
        self.device = self.settings.Read("Device", "")
        self.spoken = self.settings.Read("Spoken", "")
        self.active_model = self.settings.Read("Model", "") or None
        self.show_monitor = self.settings.ReadBool("Monitor", True)
        self.literal = False
        self.pull = None
        self.watchdog = None
        self.preview = ""
        self.destination = None
        self.in_settings = False
        default_fa = (locale.getlocale()[0] or "").lower().startswith(("fa", "persian"))
        self.fa = self.settings.ReadBool("Persian", default_fa)
        self.busy = False
        layout = wx.BoxSizer(wx.VERTICAL)

        def add(widget, grow=0):
            layout.Add(widget, grow, wx.EXPAND | wx.ALL, 6)
            return widget

        def button(label, fn):
            btn = add(wx.Button(panel, label=label))
            self.labels[btn] = label
            btn.Bind(wx.EVT_BUTTON, fn)
            return btn

        self.labels[add(wx.StaticText(panel))] = "Interface language"
        self.language = add(wx.Choice(panel, choices=["English", "فارسی"]))
        self.language.Selection = int(self.fa)
        self.language.Bind(wx.EVT_CHOICE, self.translate)
        button("Recording preferences", self.preferences)
        self.record_button = button("Record for review", self.record)
        self.status = add(wx.StaticText(panel))
        self.meter = add(wx.Gauge(panel, range=100))
        self.text = add(wx.StaticText(panel, label="", size=(450, 60)))
        self.labels[add(wx.StaticText(panel))] = "Formatting"
        self.ai = add(wx.Choice(panel))
        self.ai.Bind(wx.EVT_CHOICE, self.select_model)
        self.refresh = button("Refresh Ollama models", lambda e: self.check_models())
        self.abort = button("Cancel download", self.abort_pull)
        self.abort.Hide()
        self.info = add(wx.StaticText(panel, size=(450, 48)))
        self.labels[add(wx.StaticText(panel))] = "Dictionary"
        self.search = add(wx.SearchCtrl(panel))
        self.search.Bind(wx.EVT_TEXT, self.filter_entries)
        self.entries = words.read_text(encoding="utf8").splitlines()
        self.list = add(
            wx.ListBox(panel, choices=[x.split("|")[0] for x in self.entries]), 1
        )
        self.filter_entries()
        button("Add word", lambda e: self.edit(-1))
        button(
            "Edit selected word",
            lambda e: (
                self.edit(self.visible_rows[self.list.Selection])
                if self.list.Selection >= 0
                else None
            ),
        )
        button("Remove selected word", self.remove)
        self.held_key = None
        self.hotkey_session = None
        self.listener = keyboard.Listener(
            on_press=self.pressed, on_release=self.released
        )
        self.listener.start()
        panel.SetSizer(layout)
        outer = wx.BoxSizer(wx.VERTICAL)
        outer.Add(panel, 1, wx.EXPAND | wx.ALL, 12)
        self.monitor = controls.Monitor(self)
        self.translate()
        self.SetSizer(outer)
        panel.SetupScrolling(scroll_x=False)
        self.SetSize(self.FromDIP((550, min(740, wx.GetDisplaySize().height - 90))))
        self.clock = wx.Timer(self)
        self.Bind(wx.EVT_TIMER, self.tick, self.clock)
        self.check_models()
        self.tray = Tray(self) if wx.adv.TaskBarIcon.IsAvailable() else None
        self.Bind(wx.EVT_CLOSE, self.close)
        self.Bind(wx.EVT_CHAR_HOOK, self.key)
        self.timeout = wx.CallLater(300000, self.expired)
        self.timeout.Stop()

    def filter_entries(self, event=None):
        needle = self.search.Value.casefold()
        self.visible_rows = [
            i for i, line in enumerate(self.entries) if needle in line.casefold()
        ]
        self.list.Set([self.entries[i].split("|")[0] for i in self.visible_rows])

    def preferences(self, event):
        if self.session:
            return
        self.in_settings = True
        try:
            with controls.AudioSettings(
                self, engine, models, words.parent / "models"
            ) as dialog:
                try:
                    dialog.ShowModal()
                finally:
                    dialog.stop()
        finally:
            self.in_settings = False
        self.translate()

    def record(self, event):
        if self.recording:
            self.finish()
        elif not self.session:
            self.start(True)

    def pause(self):
        if self.recording:
            self.session.paused = not self.session.paused
            self.tick()

    def tick(self, event=None):
        if not self.recording:
            return
        elapsed = int(time.monotonic() - self.started)
        label = self.tr("Paused" if self.session.paused else "Listening…")
        if elapsed >= 270:
            label += f" · {max(0, 300 - elapsed)} s " + self.tr("remaining")
        self.status.Label = f"{label} {elapsed // 60}:{elapsed % 60:02}"
        self.monitor.state.Label = self.status.Label
        if self.tray:
            self.tray.SetIcon(
                wx.ArtProvider.GetIcon(
                    wx.ART_WARNING if elapsed >= 270 else wx.ART_INFORMATION,
                    wx.ART_OTHER,
                    (32, 32),
                ),
                self.status.Label,
            )

    def expired(self):
        self.destination = None
        self.finish()

    def stalled(self):
        if not self.session:
            return
        self.session.stop(True)
        if self.preview:
            self.recover(self.preview, self.tr("Decoder timed out. Check this draft."))
        else:
            self.reset(self.tr("Decoder timed out. Try again."))

    def abort_pull(self, event):
        if self.pull:
            self.pull.set()
        self.pull = None
        self.abort.Hide()
        self.busy = False
        self.notice = ""
        self.render_models()

    def failure(self, detail, fallback):
        return FA.get(str(detail), FA[fallback]) if self.fa else str(detail)

    def tr(self, text):
        return FA.get(text, text) if self.fa else text

    def translate(self, event=None):
        self.fa = self.language.Selection == 1
        if event:
            self.settings.WriteBool("Persian", self.fa)
            self.settings.Flush()
        self.panel.SetLayoutDirection(
            wx.Layout_RightToLeft if self.fa else wx.Layout_LeftToRight
        )
        self.monitor.SetLayoutDirection(self.panel.GetLayoutDirection())
        for widget, label in self.labels.items():
            widget.Label = self.tr(label)
        self.monitor.Layout()
        if self.session:
            self.record_button.Label = self.tr("Finish")
        else:
            self.status.Label = self.tr("Hold F8 to dictate · Esc to cancel").replace(
                "F8", self.hotkey
            )
        self.render_models()
        self.panel.Layout()

    def render_models(self):
        choices = [self.tr("Built-in (offline)"), *self.installed]
        name = local_models.preferred
        if name and name not in self.installed and local_models.is_local(name):
            choices.append(self.tr("Download via Ollama") + " · " + name)
        self.ai.Set(choices)
        self.ai.Selection = (
            self.installed.index(self.active_model) + 1
            if self.active_model in self.installed
            else 0
        )
        self.info.Label = self.tr(self.notice)
        self.info.Wrap(self.FromDIP(440))
        self.ai.Enable(not self.busy)
        self.refresh.Enable(not self.busy)

    def select_model(self, event):
        index = self.ai.Selection
        if index <= len(self.installed):
            self.active_model = self.installed[index - 1] if index > 0 else None
            self.settings.Write("Model", self.active_model or "")
            self.notice = ""
            self.render_models()
            return
        name = local_models.preferred
        if (
            wx.MessageBox(
                self.tr("Download this model from the internet through local Ollama?"),
                name,
                wx.YES_NO | wx.NO_DEFAULT,
                self,
            )
            == wx.YES
        ):
            self.check_models(name)
        else:
            self.render_models()

    def check_models(self, download=None):
        self.busy = True
        self.notice = (
            "Downloading model… Offline formatting is active."
            if download
            else "Checking local models…"
        )
        self.render_models()

        token = Event()
        self.pull = token
        self.abort.Show(bool(download))
        self.panel.Layout()

        def progress(percent):
            if self.pull is token and not self.closed:
                self.info.Label = f"{percent}%"

        def run():
            try:
                if download:
                    local_models.request(
                        download, lambda pct: wx.CallAfter(progress, pct), token
                    )
                    if token.is_set():
                        return
                names = local_models.request()
            except Exception:
                names = None
            if not self.closed:
                wx.CallAfter(self.models_ready, names, download, token)

        Thread(target=run, daemon=True).start()

    def models_ready(self, names, download, token):
        if self.closed or self.pull is not token:
            return
        self.busy = False
        self.pull = None
        self.abort.Hide()
        self.panel.Layout()
        self.installed = names if names is not None else self.installed
        self.notice = ""
        if download and download not in self.installed:
            self.notice = (
                "Download failed. Check your connection and disk space, then retry."
            )
        elif names is None:
            self.notice = (
                "Start Ollama locally, then refresh. Offline formatting is available."
            )
        elif download:
            self.active_model = download
            self.settings.Write("Model", download)
        if self.active_model not in self.installed:
            self.active_model = None
        self.render_models()

    def key(self, event):
        if event.KeyCode == wx.WXK_ESCAPE:
            self.cancel()
        else:
            event.Skip()

    def close(self, event):
        if self.tray and self.tray.IsIconInstalled() and event.CanVeto():
            event.Veto()
            self.Hide()
            return
        if self.tray:
            self.tray.RemoveIcon()
            self.tray.Destroy()
        self.closed = True
        if self.pull:
            self.pull.set()
        self.listener.stop()
        self.cancel()
        self.Destroy()

    def pressed(self, key):
        if key == getattr(keyboard.Key, self.hotkey.lower()) and self.held_key is None:
            self.held_key = key
            wx.CallAfter(self.begin_hold)
        elif key == keyboard.Key.esc:
            wx.CallAfter(self.cancel)

    def released(self, key):
        if key == self.held_key and key is not None:
            self.held_key = None
            wx.CallAfter(self.end_hold)

    def begin_hold(self):
        if not self.closed and not self.session:
            self.start()
            self.hotkey_session = self.session

    def end_hold(self):
        if self.session and self.session is self.hotkey_session:
            self.finish()
        self.hotkey_session = None

    def remove(self, event):
        i = self.visible_rows[self.list.Selection] if self.list.Selection >= 0 else -1
        if (
            i >= 0
            and wx.MessageBox(
                self.tr("Remove this word?"), self.tr("Dictionary"), wx.YES_NO
            )
            == wx.YES
        ):
            self.save(self.entries[:i] + self.entries[i + 1 :])

    def edit(self, index):
        parts = self.entries[index].split("|") if index >= 0 else [""]
        with wx.TextEntryDialog(
            self, self.tr("Preferred spelling"), self.tr("Dictionary"), parts[0].strip()
        ) as field:
            if field.ShowModal() != wx.ID_OK:
                return
            name = field.Value.strip()
        with wx.TextEntryDialog(
            self,
            self.tr("Other spellings, one per line (optional)"),
            self.tr("Dictionary"),
            "\n".join(x.strip() for x in parts[1:]),
            style=wx.OK | wx.CANCEL | wx.TE_MULTILINE,
        ) as field:
            if field.ShowModal() != wx.ID_OK:
                return
            aliases = field.Value
        if not name or "|" in name + aliases:
            wx.MessageBox(self.tr("Use a name without vertical bars."))
            return
        entry = " | ".join(
            [name] + [x.strip() for x in aliases.splitlines() if x.strip()]
        )
        items = list(self.entries)
        if index >= 0:
            items[index] = entry
        else:
            items.append(entry)
        self.save(items)

    def save(self, items):
        try:
            with tempfile.NamedTemporaryFile(
                dir=words.parent, mode="w", encoding="utf8", delete=False
            ) as f:
                f.write("\n".join(items))
            try:
                check = subprocess.run(
                    [engine, "--check", f.name],
                    capture_output=True,
                    creationflags=controls.WORKER_FLAGS,
                )
                if check.returncode:
                    wx.MessageBox(
                        self.failure(
                            check.stderr.decode(errors="replace"), "Check dictionary"
                        ),
                        self.tr("Check dictionary"),
                    )
                    return
                os.replace(f.name, words)
                self.entries = items
                self.filter_entries()
                self.status.Label = self.tr("Dictionary saved")
            finally:
                Path(f.name).unlink(missing_ok=True)
        except OSError as err:
            wx.MessageBox(
                self.failure(err, "Check the file format and folder permissions."),
                self.tr("Dictionary error"),
            )

    def finish(self):
        if self.recording:
            self.recording = False
            self.timeout.Stop()

            self.status.Label = self.tr("Finishing…")
            self.clock.Stop()
            self.monitor.state.Label = self.status.Label
            self.session.stop(False)
            self.watchdog = wx.CallLater(45000, self.stalled)

    def start(self, review=False):
        if not self.session and not self.closed and not self.in_settings:
            try:
                self.destination = None if review else target.focused()
                if not self.destination and not review:
                    self.status.Label = self.tr("Focus an editable field first.")
                    return
                flags = ["--language", self.spoken] if self.spoken else []
                if self.literal:
                    flags.append("--verbatim")
                self.session = Session(
                    self.receive,
                    self.active_model
                    if self.active_model in self.installed and not self.busy
                    else None,
                    self.device or None,
                    flags,
                )
                self.literal = False
            except Exception as err:
                wx.MessageBox(
                    self.failure(err, "Check microphone access and try again."),
                    "TinyWhis",
                )
                return
            self.timeout.Start(300000)
            self.text.Label = ""
            self.recording = True
            self.record_button.Label = self.tr("Finish")
            self.preview = ""
            self.started = time.monotonic()
            self.clock.Start(1000)
            self.tick()
            if self.show_monitor:
                self.monitor.ShowWithoutActivating()

            self.status.Label = self.tr("Listening…")

    def cancel(self):
        if self.session:
            self.session.stop(True)
            self.text.Label = ""
            self.reset(self.tr("Cancelled"))

    def reset(self, status):
        if self.watchdog:
            self.watchdog.Stop()
        self.clock.Stop()
        self.monitor.Hide()
        self.monitor.preview.ChangeValue("")
        self.text.Label = ""
        self.preview = ""
        self.destination = None
        self.record_button.Label = self.tr("Record for review")
        if not self.closed and self.tray:
            self.tray.SetIcon(self.tray.idle, status)
        self.session = None
        self.hotkey_session = None
        self.recording = False
        self.timeout.Stop()

        self.status.Label = status
        self.meter.Value = 0

    def recover(self, text, reason=""):
        title = self.tr("Insertion interrupted. Check the original field.")
        self.reset(title)
        with wx.Dialog(self, title=self.tr("Recover dictation")) as dialog:
            layout = wx.BoxSizer(wx.VERTICAL)
            label = wx.StaticText(dialog, label=reason or title)
            label.Wrap(self.FromDIP(420))
            layout.Add(label, 0, wx.ALL, 12)
            field = wx.TextCtrl(
                dialog,
                value=text,
                style=wx.TE_READONLY | wx.TE_MULTILINE,
                size=self.FromDIP((440, 150)),
            )
            layout.Add(field, 1, wx.EXPAND | wx.LEFT | wx.RIGHT, 12)
            actions = dialog.CreateButtonSizer(wx.OK | wx.CANCEL)
            dialog.FindWindowById(wx.ID_OK, dialog).SetLabel(self.tr("Copy"))
            dialog.FindWindowById(wx.ID_CANCEL, dialog).SetLabel(self.tr("Discard"))
            layout.Add(actions, 0, wx.EXPAND | wx.ALL, 12)
            dialog.SetSizerAndFit(layout)
            while dialog.ShowModal() == wx.ID_OK:
                if wx.TheClipboard.Open():
                    try:
                        if wx.TheClipboard.SetData(wx.TextDataObject(text)):
                            wx.TheClipboard.Flush()
                            self.status.Label = self.tr("Copied")
                            break
                    finally:
                        wx.TheClipboard.Close()
                label.Label = self.tr(
                    "Clipboard unavailable. Select the text to copy it."
                )

    def receive(self, session, msg):
        if session is not self.session:
            return
        if "warning" in msg:
            self.notice = self.failure(
                msg["warning"], "Check the language and formatting settings."
            )
            self.render_models()
        elif "error" in msg:
            self.cancel()
            self.status.Label = self.failure(
                msg["error"], "Unable to decode. Check models and dictionary."
            )
        elif "peak" in msg:
            self.meter.Value = min(100, int(150 * msg["peak"] ** 0.5))
        elif "partial" in msg:
            self.preview = msg["partial"]
            self.monitor.preview.ChangeValue(self.preview)
            self.monitor.preview.ShowPosition(len(self.preview))
            self.text.Label = self.preview[-75:]
        elif "final" in msg:
            self.text.Label = ""
            if not msg["final"]:
                self.reset(self.tr("No speech detected"))
                return
            try:
                if not self.destination:
                    self.recover(msg["final"], self.tr("Review dictation"))
                    return
                inserted = target.insert(self.destination, msg["final"])
            except Exception as err:
                self.recover(
                    msg["final"],
                    self.failure(
                        err, "Insertion interrupted. Check the original field."
                    ),
                )
                return
            if inserted:
                self.reset(self.tr("Inserted"))
            else:
                self.recover(msg["final"])
        elif "download" in msg:
            self.status.Label = self.tr("Downloading language pack…")
        elif self.recording:
            self.status.Label = self.tr("Listening · ") + msg["language"]


if __name__ == "__main__":
    app = wx.App()
    if hasattr(app, "SetAppearance") and hasattr(wx, "APP_APPEARANCE_SYSTEM"):
        app.SetAppearance(wx.APP_APPEARANCE_SYSTEM)
    window = Window()
    window.Show()
    app.MainLoop()
