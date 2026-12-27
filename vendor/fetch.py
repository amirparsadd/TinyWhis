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

    def verified(path):
        if not path.is_file():
            return False
        b = path.read_bytes()
        return hashlib.sha1(f"blob {len(b)}\0".encode() + b).hexdigest() == i["sha"]

    if verified(f):
        return
    tmp = f.with_name(f.name + ".part")
    try:
        for host in (
            f"https://raw.githubusercontent.com/dkaraush/tinyasr/{rev}/",
            f"https://cdn.jsdelivr.net/gh/dkaraush/tinyasr@{rev}/",
        ):
            result = subprocess.run(
                [
                    "curl",
                    "-q",
                    "-fsSL",
                    "--retry",
                    "4",
                    "--max-time",
                    "180",
                    host + p,
                    "-o",
                    tmp,
                ],
                check=False,
            )
            if result.returncode == 0 and verified(tmp):
                tmp.replace(f)
                return
        raise RuntimeError(f"Could not download and verify {p}")
    finally:
        tmp.unlink(missing_ok=True)


with concurrent.futures.ThreadPoolExecutor(4) as pool:
    list(pool.map(fetch, json.loads(pathlib.Path("tree.json").read_text())["tree"]))
