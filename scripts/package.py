"""Bundle the native worker and portable client with offline assets."""

import os
import platform
import zipfile
from pathlib import Path

binary = "tinywhis.exe" if os.name == "nt" else "tinywhis"
files = [Path("target/release") / binary, Path("design/tinywhis.svg")]
files += list(Path("desktop").glob("*.py"))
files += [
    Path("src/packs.json"),
    Path("desktop") / ("setup-windows.cmd" if os.name == "nt" else "setup-linux.sh"),
]
files += [
    Path(name)
    for name in (
        "README.md",
        "NOTICE.md",
        "SILERO-LICENSE",
        "LICENSE",
        "UNICODE-LICENSE",
        "PHONE-LICENSE",
        "EMOJIBASE-LICENSE",
    )
]
files += [
    Path("vendor/upstream/models") / name
    for name in ("en-fa.tzf", "tinylid.bin", "tinypar.tpar", "silero_vad.onnx")
]
with zipfile.ZipFile(
    f"TinyWhis-{platform.system()}.zip", "w", zipfile.ZIP_DEFLATED
) as bundle:
    for file in files:
        bundle.write(file)
