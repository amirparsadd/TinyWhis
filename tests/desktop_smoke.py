"""Run from the installed application directory on a disposable desktop with synthetic input."""

import sys
import time
import wave
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path.cwd() / "desktop"))
import app as client  # noqa: E402
import numpy as np  # noqa: E402
import wx  # noqa: E402


class Input:
    def __init__(self, callback, **options):
        self.callback = callback

    def start(self):
        pass

    def close(self):
        pass


before = (1, 2, "prefix", "replace", "suffix")
after = (1, 2, "prefixa\r\nb", "", "suffix")
assert client.target.matches_insertion(after, before, "a\nb")
assert not client.target.matches_insertion(before, before, "a\nb")

app = wx.App()
window = client.Window()
window.text.Label = "private draft"
window.reset("Ready")
assert not window.text.Label
key = getattr(client.keyboard.Key, window.hotkey.lower())
with patch.object(window, "start") as start:
    window.pressed(key)
    window.pressed(client.keyboard.Key.esc)
    window.pressed(key)
    window.released(key)
    app.Yield()
    start.assert_called_once()
window.fa = True
assert (
    window.failure("unknown English server error", "Check dictionary")
    == "واژه‌نامه را بررسی کنید"
)
window.fa = False
assert window.failure("network error", "Check dictionary") == "network error"
window.Show()
editor = wx.Frame(None, title="Disposable editor")
field = wx.TextCtrl(editor)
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

        # Inspect the real modal recovery dialog and exercise its Copy action.
        recovered = []

        def copy_result(recovered=recovered):
            for dialog in wx.GetTopLevelWindows():
                if isinstance(dialog, wx.Dialog) and dialog.IsModal():
                    for child in dialog.Children:
                        if isinstance(child, wx.TextCtrl):
                            recovered.append(child.Value)
                    dialog.EndModal(wx.ID_OK)
                    return
            wx.CallLater(50, copy_result)

        wx.CallLater(50, copy_result)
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
        assert len(recovered) == 1 and expected in recovered[0].lower(), ascii(
            recovered
        )
        field.Paste()
        pump(lambda recovered=recovered: field.Value == recovered[0])
        field.Clear()
window.Close(True)
editor.Destroy()
app.Yield()
print("Packaged application, audio, pause, recovery and editor passed")
