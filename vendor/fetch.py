import concurrent.futures
import hashlib
import json
import pathlib
import subprocess

rev = "39021c5372df3d311c9968583c60331e03ab097b"


def fetch(i):
    p = i["path"]
    if i["type"] != "blob" or not (
        p.startswith("src/")
        or p
        in [
            "LICENSE",
            "Cargo.toml",
            "README.md",
            "include/tinyasr.h",
            "models/silero_vad.onnx.gz",
            "models/tinylid.bin.gz",
            "models/tinypar.tpar.gz",
            "models/en-fa.tzf.gz",
        ]
    ):
        return
    f = pathlib.Path("upstream") / p
    f.parent.mkdir(parents=True, exist_ok=True)
    if not f.exists():
        subprocess.run(
            [
                "curl",
                "-fsSL",
                "--retry",
                "3",
                "https://raw.githubusercontent.com/dkaraush/tinyasr/" + rev + "/" + p,
                "-o",
                f,
            ],
            check=True,
        )
    b = f.read_bytes()
    assert hashlib.sha1(f"blob {len(b)}\0".encode() + b).hexdigest() == i["sha"], p


with concurrent.futures.ThreadPoolExecutor(8) as pool:
    list(pool.map(fetch, json.loads(pathlib.Path("tree.json").read_text())["tree"]))
