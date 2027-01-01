"""Portable audio input, language management and recording feedback."""

import json
import subprocess
from pathlib import Path
from threading import Thread

import sounddevice as sd
import wx

WORKER_FLAGS = getattr(subprocess, "CREATE_NO_WINDOW", 0)
ROOT = Path(__file__).resolve().parents[1]
PACKS = json.loads((ROOT / "src/packs.json").read_text())
KEYS = [f"F{i}" for i in range(1, 21)]


class Monitor(wx.Frame):
    def __init__(self, parent):
        super().__init__(
            parent,
            title="TinyWhis",
            style=wx.STAY_ON_TOP | wx.FRAME_TOOL_WINDOW | wx.CAPTION | wx.RESIZE_BORDER,
        )
        box = wx.BoxSizer(wx.VERTICAL)
        self.state = wx.StaticText(self)
        self.preview = wx.TextCtrl(
            self, style=wx.TE_READONLY | wx.TE_MULTILINE, size=(380, 100)
        )
        box.Add(self.state, 0, wx.ALL, 8)
        box.Add(self.preview, 1, wx.EXPAND | wx.LEFT | wx.RIGHT, 8)
        buttons = wx.BoxSizer(wx.HORIZONTAL)
        for label, action in (
            ("Pause / resume", parent.pause),
            ("Finish", parent.finish),
            ("Cancel", parent.cancel),
        ):
            button = wx.Button(self, label=parent.tr(label))
            parent.labels[button] = label
            button.Bind(wx.EVT_BUTTON, lambda event, fn=action: fn())
            buttons.Add(button, 0, wx.ALL, 4)
        box.Add(buttons, 0, wx.ALIGN_CENTER)
        self.SetSizerAndFit(box)
        self.Bind(wx.EVT_CHAR_HOOK, self.key)

    def key(self, event):
        if event.KeyCode == wx.WXK_ESCAPE:
            self.GetParent().cancel()
        else:
            event.Skip()


class AudioSettings(wx.Dialog):
    def __init__(self, parent, engine, models, folder):
        super().__init__(parent, title=parent.tr("Recording preferences"))
        self.owner = parent
        self.job = None
        self.test = None
        self.box = wx.BoxSizer(wx.VERTICAL)
        self.devices = [
            (i, d) for i, d in enumerate(sd.query_devices()) if d["max_input_channels"]
        ]
        self.device = self.choice(
            "Microphone",
            [parent.tr("System default")] + [d["name"] for _, d in self.devices],
            parent.device,
        )
        self.key = self.choice("Hold to dictate", KEYS, parent.hotkey)
        self.key.Bind(wx.EVT_KEY_DOWN, self.capture_key)
        self.meter = wx.Gauge(self, range=100)
        self.box.Add(self.meter, 0, wx.EXPAND | wx.ALL, 5)
        self.button("Test microphone", self.test_input)
        self.preview = wx.CheckBox(self, label=parent.tr("Show recording window"))
        self.preview.Value = parent.show_monitor
        self.box.Add(self.preview, 0, wx.ALL, 6)
        self.literal = wx.CheckBox(self, label=parent.tr("Literal next recording"))
        self.literal.Value = parent.literal
        self.box.Add(self.literal, 0, wx.ALL, 6)
        self.engine, self.models, self.folder = engine, models, folder
        self.language = self.choice(
            "Spoken language", [parent.tr("Automatic"), *sorted(PACKS)], parent.spoken
        )
        self.language.Bind(wx.EVT_CHOICE, self.describe)
        self.message = wx.StaticText(self, size=(390, 55))
        self.box.Add(self.message, 0, wx.ALL, 6)
        self.action = self.button("Download", self.download)
        self.describe()
        self.box.Add(self.CreateButtonSizer(wx.OK | wx.CANCEL), 0, wx.ALL, 8)
        self.Bind(wx.EVT_BUTTON, self.save, id=wx.ID_OK)
        self.SetSizerAndFit(self)

    def capture_key(self, event):
        index = event.KeyCode - wx.WXK_F1
        if 0 <= index < len(KEYS):
            self.key.Selection = index
        else:
            event.Skip()

    def choice(self, label, items, wanted):
        self.box.Add(
            wx.StaticText(self, label=self.owner.tr(label)), 0, wx.LEFT | wx.TOP, 6
        )
        menu = wx.Choice(self, choices=items)
        menu.Selection = items.index(wanted) if wanted in items else 0
        self.box.Add(menu, 0, wx.ALL | wx.EXPAND, 6)
        return menu

    def button(self, label, fn):
        button = wx.Button(self, label=self.owner.tr(label))
        button.Bind(wx.EVT_BUTTON, fn)
        self.box.Add(button, 0, wx.ALL, 6)
        return button

    def stop(self):
        if self.test:
            self.test.close()
            self.test = None
        if self.job:
            self.job.kill()
            self.job = None

    def test_input(self, event):
        if self.test:
            self.test.close()
            self.test = None
            self.meter.Value = 0
            return

        def meter(data, frames, timing, status):
            level = min(100, int(200 * abs(data).max()))
            wx.CallAfter(lambda: self and self.test and self.meter.SetValue(level))

        try:
            self.test = sd.InputStream(
                device=self.device.StringSelection if self.device.Selection else None,
                channels=1,
                callback=meter,
            )
            self.test.start()
        except Exception as err:
            wx.MessageBox(
                self.owner.failure(err, "Check microphone access and try again.")
            )

    def describe(self, event=None):
        file = PACKS.get(self.language.StringSelection)
        self.available = not file or (self.models / file).is_file()
        if file and not self.available and (self.folder / file).is_file():
            self.available = (
                subprocess.run(
                    [self.engine, "--verify-pack", self.folder, file],
                    capture_output=True,
                    creationflags=WORKER_FLAGS,
                ).returncode
                == 0
            )
        self.action.Enable(
            bool(file) and not (self.models / file).is_file() if file else False
        )
        self.action.Label = self.owner.tr(
            "Remove" if self.available else "Download / repair"
        )
        self.shared = ", ".join(k for k, v in PACKS.items() if v == file)
        self.message.Label = self.shared or self.owner.tr("Automatic")
        self.message.Wrap(380)

    def download(self, event):
        if self.job:
            self.job.kill()
            return
        code = self.language.StringSelection
        file = PACKS[code]
        if self.available:
            if (
                wx.MessageBox(
                    self.shared,
                    self.owner.tr("Remove shared pack?"),
                    wx.YES_NO | wx.NO_DEFAULT,
                )
                != wx.YES
            ):
                return
            (self.folder / file).unlink(missing_ok=True)
            (self.folder / file).with_suffix(".digest").unlink(missing_ok=True)
            if PACKS.get(self.owner.spoken) == file:
                self.owner.spoken = ""
                self.owner.settings.Write("Spoken", "")
            self.describe()
            return
        job = subprocess.Popen(
            [self.engine, "--download", self.models, self.folder, code],
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            creationflags=WORKER_FLAGS,
        )
        self.job = job
        self.language.Disable()
        self.action.Label = self.owner.tr("Cancel")

        def update(text):
            if self and self.job is job:
                self.message.Label = text

        def end():
            if self and self.job is job:
                self.job = None
                self.language.Enable()
                self.describe()
                if job.returncode:
                    self.message.Label = self.owner.tr(
                        "Download stopped. Retry when ready."
                    )

        def pull():
            for line in job.stdout:
                try:
                    row = json.loads(line)
                    wx.CallAfter(
                        update,
                        f"{row['received'] // 1024} / {row['total'] // 1024} KiB",
                    )
                except (KeyError, ValueError):
                    continue
            job.wait()
            wx.CallAfter(end)

        Thread(target=pull, daemon=True).start()

    def save(self, event):
        if self.job or not self.available:
            wx.MessageBox(self.owner.tr("Download this pack first."))
            return
        if (
            self.key.StringSelection in ("F1", "F5", "F11", "F12")
            and wx.MessageBox(
                self.owner.tr("This key is often used by other apps. Continue?"),
                "TinyWhis",
                wx.YES_NO,
            )
            != wx.YES
        ):
            return
        w = self.owner
        w.device = self.device.StringSelection if self.device.Selection else ""
        w.hotkey = self.key.StringSelection
        w.spoken = self.language.StringSelection if self.language.Selection else ""
        w.show_monitor = self.preview.Value
        w.literal = self.literal.Value
        for key, value in (
            ("Device", w.device),
            ("Hotkey", w.hotkey),
            ("Spoken", w.spoken),
        ):
            w.settings.Write(key, value)
        w.settings.WriteBool("Monitor", w.show_monitor)
        w.settings.Flush()
        self.EndModal(wx.ID_OK)
