#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
sudo apt-get update
sudo apt-get install -y python3-venv python3-wxgtk4.0 python3-pyatspi libportaudio2
/usr/bin/python3 -m venv --system-site-packages .venv
.venv/bin/python -m pip install sounddevice pynput soxr numpy
if [[ -f target/release/tinywhis ]]; then chmod +x target/release/tinywhis; fi
echo 'Launch with .venv/bin/python desktop/app.py'
