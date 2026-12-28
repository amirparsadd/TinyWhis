"""Generate disposable audio locally from synthetic text."""

import subprocess
from pathlib import Path

folder = Path("build/fixtures")
folder.mkdir(exist_ok=True, parents=True)


def speech(text, voice=None):
    source = folder / "speech.aiff"
    options = ["-v", voice] if voice else []
    subprocess.run(["say", *options, "-o", source, text], check=True)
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

# This voice starts abruptly and previously lost the entire second clause.
voices = subprocess.check_output(["say", "-v", "?"], text=True)
onset = folder / "immediate.raw"
onset.unlink(missing_ok=True)
if any(line.startswith("Samantha ") for line in voices.splitlines()):
    onset.write_bytes(
        speech("Please deliver the", "Samantha")
        + bytes(5 * 64000)
        + speech("package tomorrow morning.", "Samantha")
    )

dutch = folder / "dutch.raw"
dutch.unlink(missing_ok=True)
if any(line.startswith("Xander ") for line in voices.splitlines()):
    dutch.write_bytes(
        speech(
            "Goedemorgen allemaal, ik wil vandaag graag met jullie praten over het weer in Nederland.",
            "Xander",
        )
    )
