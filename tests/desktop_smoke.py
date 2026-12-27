"""Run inside the extracted ZIP on a disposable desktop with synthetic input."""

import sys
import time
import wave
from pathlib import Path
from unittest.mock import patch

import numpy as np
import wx

sys.path.insert(0, str(Path.cwd() / "desktop"))
import app as client  # noqa: E402


class Input:
    def __init__(self, callback, **options):
        self.callback = callback

    def start(self):
        pass

    def close(self):
        pass


app = wx.App()
window = client.Window()
window.Show()
editor = wx.Frame(None, title="Disposable editor")
field = wx.TextCtrl(editor, style=wx.TE_MULTILINE)
editor.Show()
editor.Raise()
field.SetFocus()


def pump(done, seconds=15):
    until = time.monotonic() + seconds
    while not done() and time.monotonic() < until:
        app.Yield()
        time.sleep(0.02)
    assert done()


pump(lambda: window.IsShown() and field.IsShown())
with (
    patch.object(client.sd, "RawInputStream", Input),
    patch.object(
        client.sd, "query_devices", return_value={"default_samplerate": 16000}
    ),
):
    for lang, expected in [("en", "package"), ("fa", "سلام")]:
        window.spoken = lang

        def recover(text, reason=""):
            field.WriteText(text)
            window.reset(reason)

        window.recover = recover
        window.start(True)
        assert window.recording
        window.pause()
        assert window.session.paused
        window.pause()
        with wave.open(str(Path(__file__).parent / "audio" / (lang + ".wav"))) as clip:
            while block := clip.readframes(640):
                window.session.audio(
                    (
                        np.frombuffer(block, dtype="<i2").astype("float32") / 32768
                    ).tobytes(),
                    0,
                    None,
                    False,
                )
        window.finish()
        pump(lambda: window.session is None)
        assert expected in field.Value.lower(), (field.Value, window.status.Label)
        field.Clear()
window.Close(True)
editor.Destroy()
app.Yield()
print("Packaged application, audio, pause, recovery and editor passed")
