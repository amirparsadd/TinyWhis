"""Check real PortAudio input, decoder and cross-process AT-SPI delivery."""

import subprocess
import sys
import time
from pathlib import Path

import wx

sys.path.insert(0, str(Path.cwd() / "desktop"))
import app as client  # noqa: E402


def unexpected_dialog(message, *args, **kwargs):
    raise AssertionError(ascii(message))


app = wx.App()
wx.MessageBox = unexpected_dialog
print(client.sd.query_devices(), flush=True)
window = client.Window()
window.show_monitor = False


def unexpected_recovery(text, reason=""):
    raise AssertionError((ascii(text), ascii(reason)))


window.recover = unexpected_recovery
window.device = "pulse"


def pump(done, seconds=15):
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        app.Yield()
        if done():
            return
        time.sleep(0.02)

    def dump(item, depth):
        if depth > 4:
            return
        print(
            item.getRoleName(),
            ascii(item.name),
            item.getState().getStates(),
            flush=True,
        )
        for child in item:
            if child is not None:
                dump(child, depth + 1)

    dump(client.target.at.Registry.getDesktop(0), 0)
    raise AssertionError(window.status.Label)


def editor():
    dest = client.target.focused()
    return dest and dest[0].name == "TinyWhis test input"


subprocess.run(
    [
        "xdotool",
        "search",
        "--sync",
        "--onlyvisible",
        "--name",
        "^TinyWhis test editor$",
        "windowactivate",
        "--sync",
        "mousemove",
        "--window",
        "%1",
        "30",
        "14",
        "click",
        "1",
    ],
    check=True,
    timeout=15,
)
pump(editor)
for language, word in [("en", "package"), ("fa", "سلام")]:
    window.spoken = language
    window.start()
    assert window.recording
    node, pos = window.destination
    assert node.name == "TinyWhis test input"
    clip = Path(__file__).parent / "audio" / (language + ".wav")
    play = subprocess.Popen(["paplay", "--device=fixture", clip])
    pump(lambda play=play: play.poll() is not None)
    assert play.returncode == 0
    end = time.monotonic() + 0.6
    pump(lambda end=end: time.monotonic() >= end)
    window.finish()
    pump(lambda: window.session is None)
    text = node.queryText()
    result = text.getText(pos, -1)
    assert word in result.lower(), ascii(result)
    print(language, "virtual mic and GTK delivery passed", flush=True)
    text.setCaretOffset(text.characterCount)
    pump(lambda text=text: text.caretOffset == text.characterCount)
    old = client.target.focused()
    text.setCaretOffset(0)
    pump(lambda text=text: text.caretOffset == 0)
    assert not client.target.insert(old, "wrong place")
    assert text.getText(pos, -1) == result
    text.setCaretOffset(text.characterCount)
    pump(lambda text=text: text.caretOffset == text.characterCount)
window.Close(True)
app.Yield()
