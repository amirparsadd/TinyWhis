#!/usr/bin/env bash
# Run only inside a disposable Xvfb session. Route playback to a null sink.
set -euo pipefail
tests=$(cd "$(dirname "$0")" && pwd)
export XDG_RUNTIME_DIR="$(mktemp -d)"
export GTK_MODULES=gail:atk-bridge
export NO_AT_BRIDGE=0
pulseaudio --start --exit-idle-time=-1
pactl load-module module-null-sink sink_name=fixture rate=48000 channels=1
export PULSE_SOURCE=fixture.monitor
export PULSE_SINK=fixture
openbox >/dev/null 2>&1 &
timeout 15 bash -c 'until xprop -root _NET_SUPPORTING_WM_CHECK | grep -q "window id"; do sleep .1; done'
/usr/bin/python3 "$tests/gtk_editor.py" &
editor=$!
trap 'kill "$editor" || true; pulseaudio --kill' EXIT
/usr/bin/python3 -Es "$tests/linux_audio.py"
