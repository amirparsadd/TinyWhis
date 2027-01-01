"""Build the native Windows or Ubuntu installer on its target platform."""

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import tomllib

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build"
VERSION = tomllib.loads((ROOT / "Cargo.toml").read_text())["package"]["version"]


def stage(app):
    binary = "tinywhis.exe" if os.name == "nt" else "tinywhis"
    files = [Path("target/release") / binary, Path("design/tinywhis.svg")]
    files += [file.relative_to(ROOT) for file in (ROOT / "desktop").glob("*.py")]
    files.append(Path("src/packs.json"))
    files += [
        Path(name)
        for name in (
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
    for file in files:
        (app / file).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / file, app / file)

    # Keep wheel metadata and licenses. No package manager runs on first launch.
    packages = ["sounddevice", "pynput", "soxr", "numpy"]
    if os.name == "nt":
        packages += ["wxPython", "uiautomation"]
    subprocess.run(
        [
            sys.executable,
            "-m",
            "pip",
            "install",
            "--no-compile",
            "--target",
            str(app / "desktop"),
            *packages,
        ],
        check=True,
    )


def windows(app):
    stage(app)
    # Copy only the interpreter and standard library, never the runner's site-packages.
    base = Path(sys.base_prefix)
    runtime = app / "python"
    runtime.mkdir()
    for pattern in (
        "python.exe",
        "pythonw.exe",
        "python*.dll",
        "vcruntime*.dll",
        "LICENSE.txt",
    ):
        for file in base.glob(pattern):
            shutil.copy2(file, runtime)
    shutil.copytree(base / "DLLs", runtime / "DLLs")
    shutil.copytree(
        base / "Lib",
        runtime / "Lib",
        ignore=shutil.ignore_patterns(
            "site-packages", "__pycache__", "test", "ensurepip"
        ),
    )
    # Isolate the installed interpreter from machine and user Python installations.
    (runtime / "python312._pth").write_text(".\nDLLs\nLib\n..\\desktop\n")
    compiler = Path(os.environ["PROGRAMFILES(X86)"]) / "Inno Setup 6/ISCC.exe"
    subprocess.run(
        [
            str(compiler),
            "/Qp",
            f"/DVersion={VERSION}",
            f"/DSource={app}",
            f"/O{BUILD}",
            str(ROOT / "scripts/windows.iss"),
        ],
        check=True,
    )


def ubuntu(package):
    app = package / "usr/lib/tinywhis"
    stage(app)
    for name in ("DEBIAN", "usr/bin", "usr/share/applications", "usr/share/pixmaps"):
        (package / name).mkdir(parents=True, exist_ok=True)
    (package / "DEBIAN/control").write_text(
        f"""Package: tinywhis
Version: {VERSION}
Architecture: amd64
Section: sound
Priority: optional
Maintainer: TinyWhis <amirparsadd@users.noreply.github.com>
Depends: python3 (>= 3.12), python3 (<< 3.13), python3-wxgtk4.0, python3-pyatspi, libportaudio2, curl, libc6 (>= 2.39), libstdc++6
Description: Offline English and Persian dictation for X11
"""
    )
    launcher = package / "usr/bin/tinywhis"
    launcher.write_text(
        '#!/bin/sh\nexec /usr/bin/python3 -Es /usr/lib/tinywhis/desktop/app.py "$@"\n'
    )
    launcher.chmod(0o755)
    shutil.copy2(
        app / "design/tinywhis.svg", package / "usr/share/pixmaps/tinywhis.svg"
    )
    (package / "usr/share/applications/tinywhis.desktop").write_text(
        """[Desktop Entry]
Type=Application
Name=TinyWhis
Exec=tinywhis
Icon=tinywhis
Categories=AudioVideo;Audio;Accessibility;
Terminal=false
"""
    )
    subprocess.run(
        [
            "dpkg-deb",
            "--root-owner-group",
            "--build",
            package,
            BUILD / "TinyWhis-Linux.deb",
        ],
        check=True,
    )


if __name__ == "__main__":
    if sys.version_info[:2] != (3, 12):
        raise SystemExit("Package with Python 3.12")
    BUILD.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=BUILD) as folder:
        if sys.platform == "win32":
            windows(Path(folder) / "app")
        elif sys.platform == "linux":
            ubuntu(Path(folder) / "package")
        else:
            raise SystemExit("Use bash scripts/dmg.sh on macOS")
