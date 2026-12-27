"""Windows and Linux native widget client. Requires wxPython and sounddevice."""

import json
import locale
import os
import subprocess
import tempfile
from array import array
from pathlib import Path
from queue import Full, Queue
from threading import Thread

import sounddevice as sd
import wx
import wx.adv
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
    def __init__(self, callback, ai):
        self.callback = callback
        self.queue = Queue(100)
        self.stream = sd.RawInputStream(
            samplerate=16000,
            blocksize=640,
            channels=1,
            dtype="float32",
            callback=self.audio,
        )
        try:
            self.task = subprocess.Popen(
                [engine, models, words] + (["--local-ollama"] if ai else []),
                env=dict(os.environ, TINYWHIS_OLLAMA_MODEL=ai) if ai else None,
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
                    pipe.write(buf)
                    pipe.flush()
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
        self.panel = panel = wx.Panel(self)
        self.labels = {}
        self.closed = False
        self.active_model = None
        self.installed = []
        self.notice = ""
        self.settings = wx.Config("TinyWhis")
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
        self.status = add(wx.StaticText(panel))
        self.meter = add(wx.Gauge(panel, range=100))
        self.text = add(wx.StaticText(panel, label="", size=(450, 60)))
        self.labels[add(wx.StaticText(panel))] = "Formatting"
        self.ai = add(wx.Choice(panel))
        self.ai.Bind(wx.EVT_CHOICE, self.select_model)
        self.refresh = button("Refresh Ollama models", lambda e: self.check_models())
        self.info = add(wx.StaticText(panel, size=(450, 48)))
        self.labels[add(wx.StaticText(panel))] = "Dictionary"
        self.entries = words.read_text(encoding="utf8").splitlines()
        self.list = add(
            wx.ListBox(panel, choices=[x.split("|")[0] for x in self.entries]), 1
        )
        button("Add word", lambda e: self.edit(-1))
        button(
            "Edit selected word",
            lambda e: (
                self.edit(self.list.Selection) if self.list.Selection >= 0 else None
            ),
        )
        button("Remove selected word", self.remove)
        self.listener = keyboard.Listener(
            on_press=self.pressed, on_release=self.released
        )
        self.listener.start()
        panel.SetSizer(layout)
        outer = wx.BoxSizer(wx.VERTICAL)
        outer.Add(panel, 1, wx.EXPAND | wx.ALL, 12)
        self.translate()
        self.SetSizerAndFit(outer)
        self.check_models()
        self.tray = Tray(self) if wx.adv.TaskBarIcon.IsAvailable() else None
        self.Bind(wx.EVT_CLOSE, self.close)
        self.Bind(wx.EVT_CHAR_HOOK, self.key)
        self.timeout = wx.CallLater(300000, self.finish)
        self.timeout.Stop()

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
        for widget, label in self.labels.items():
            widget.Label = self.tr(label)
        if not self.session:
            self.status.Label = self.tr("Hold F8 to dictate · Esc to cancel")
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
            self.active_model = None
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

        def run():
            try:
                if download:
                    local_models.request(download)
                names = local_models.request()
            except Exception:
                names = None
            if not self.closed:
                wx.CallAfter(self.models_ready, names, download)

        Thread(target=run, daemon=True).start()

    def models_ready(self, names, download):
        if self.closed:
            return
        self.busy = False
        self.installed = names or []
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
        self.listener.stop()
        self.cancel()
        self.Destroy()

    def pressed(self, key):
        if key == keyboard.Key.f8:
            wx.CallAfter(self.start)
        elif key == keyboard.Key.esc:
            wx.CallAfter(self.cancel)

    def released(self, key):
        if key == keyboard.Key.f8:
            wx.CallAfter(self.finish)

    def remove(self, event):
        i = self.list.Selection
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
                check = subprocess.run([engine, "--check", f.name], capture_output=True)
                if check.returncode:
                    wx.MessageBox(check.stderr.decode(), self.tr("Check dictionary"))
                    return
                os.replace(f.name, words)
                self.entries = items
                self.list.Set([x.split("|")[0] for x in items])
                self.status.Label = self.tr("Dictionary saved")
            finally:
                Path(f.name).unlink(missing_ok=True)
        except OSError as err:
            wx.MessageBox(str(err), self.tr("Dictionary error"))

    def finish(self):
        if self.recording:
            self.recording = False
            self.timeout.Stop()

            self.status.Label = self.tr("Finishing…")
            self.session.stop(False)

    def start(self):
        if not self.session:
            try:
                self.destination = target.focused()
                if not self.destination:
                    self.status.Label = self.tr("Focus an editable field first.")
                    return
                self.session = Session(self.receive, self.active_model)
            except Exception as err:
                wx.MessageBox(
                    str(err), self.tr("Check microphone access and try again.")
                )
                return
            self.timeout.Start(300000)
            self.text.Label = ""
            self.recording = True

            self.status.Label = self.tr("Listening…")

    def cancel(self):
        if self.session:
            self.session.stop(True)
            self.text.Label = ""
            self.reset(self.tr("Cancelled"))

    def reset(self, status):
        self.session = None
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
            self.active_model = None
            self.notice = msg["warning"]
            self.render_models()
        elif "error" in msg:
            self.cancel()
            self.status.Label = self.tr(msg["error"])
        elif "peak" in msg:
            self.meter.Value = min(100, int(150 * msg["peak"] ** 0.5))
        elif "partial" in msg:
            self.text.Label = msg["partial"][-75:]
        elif "final" in msg:
            self.text.Label = ""
            if not msg["final"]:
                self.reset(self.tr("No speech detected"))
                return
            try:
                inserted = target.insert(self.destination, msg["final"])
            except Exception as err:
                self.recover(msg["final"], str(err))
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
