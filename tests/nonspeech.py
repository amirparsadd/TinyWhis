"""Non-speech controls for the quiet-input retry."""

import json
import math
import os
import random
import struct
import subprocess
import tempfile
from pathlib import Path

base = Path(os.getenv("RESOURCES", "build/TinyWhis.app/Contents/Resources"))
rng = random.Random(44)
with tempfile.TemporaryDirectory() as tmp:
    words = Path(tmp) / "dictionary.txt"
    words.write_text("TinyWhis | tiny whiz\nYC | Why See")
    for case in ["silence", "tone", "noise", "clicks", "hum"]:
        for seconds in (1, 3):
            values = []
            for j in range(16000 * seconds):
                x = 2 * math.pi * j / 16000
                values.append(
                    {
                        "silence": 0,
                        "noise": rng.uniform(-0.02, 0.02),
                        "tone": 0.1 * math.sin(440 * x),
                        "clicks": 0.3 if j % 3947 == 0 else 0,
                        "hum": 0.005 * math.sin(60 * x) + 0.002 * math.sin(120 * x),
                    }[case]
                )
            audio = struct.pack(f"<{len(values)}f", *values)
            out = subprocess.check_output(
                [base / "engine", base / "models", words], input=audio
            )
            result = json.loads(out.splitlines()[-1])
            print(case, seconds, result["final"], flush=True)
            assert result["final"] == ""
