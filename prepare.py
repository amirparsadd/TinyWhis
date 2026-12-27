"""Prepare the pinned source and local runtime assets before Cargo runs."""

import gzip
import os
import runpy
import shutil
from pathlib import Path

os.chdir(Path(__file__).resolve().parent / "vendor")
runpy.run_path("fetch.py")
for name in ("tinylid.bin", "tinypar.tpar", "silero_vad.onnx", "en-fa.tzf"):
    path = Path("upstream/models") / name
    with gzip.open(str(path) + ".gz") as src, path.open("wb") as dest:
        shutil.copyfileobj(src, dest)
