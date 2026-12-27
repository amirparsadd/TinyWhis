"""Generate disposable audio locally from synthetic text."""

import subprocess
from pathlib import Path

folder = Path("build/fixtures")
folder.mkdir(exist_ok=True, parents=True)


def speech(text):
    source = folder / "speech.aiff"
    subprocess.run(["say", "-o", source, text], check=True)
    return subprocess.check_output(
        [
            "ffmpeg",
            "-loglevel",
            "error",
            "-i",
            source,
            "-ac",
            "1",
            "-ar",
            "16000",
            "-f",
            "f32le",
            "-",
        ]
    )


(folder / "question.raw").write_bytes(
    speech("Can you send the draft to the team by Friday?")
)
(folder / "silence.raw").write_bytes(bytes(3 * 64000))
(folder / "pause.raw").write_bytes(
    speech("Please deliver the")
    + bytes(5 * 64000)
    + speech("package tomorrow morning.")
)
