"""Exercise both local server contracts with a disposable loopback endpoint."""

import json
import os
import subprocess
import tempfile
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

requests = []
transcript = "Local speech"


class Handler(BaseHTTPRequestHandler):
    def do_POST(self):
        body = self.rfile.read(int(self.headers["content-length"]))
        requests.append((self.path, body))
        if self.path == "/v1/audio/transcriptions":
            reply = {"text": transcript}
        elif self.path == "/api/show":
            reply = {"details": {}}
            if json.loads(body)["model"] == "alias":
                reply["remote_host"] = "remote"
        elif self.path == "/api/chat":
            reply = {"message": {"content": "Local speech!"}}
        else:
            self.send_error(404)
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(json.dumps(reply).encode())


base = Path("build/TinyWhis.app/Contents/Resources")
with (
    HTTPServer(("127.0.0.1", 0), Handler) as server,
    tempfile.TemporaryDirectory() as tmp,
):
    threading.Thread(target=server.serve_forever, daemon=True).start()
    words = Path(tmp) / "dictionary.txt"
    words.touch()
    env = dict(
        os.environ,
        TINYWHIS_WHISPER_PORT=str(server.server_port),
        TINYWHIS_OLLAMA_PORT=str(server.server_port),
        TINYWHIS_WHISPER_MODEL="demo-asr",
        TINYWHIS_OLLAMA_MODEL="demo-text",
    )

    def run(data, *flags):
        requests.clear()
        output = subprocess.check_output(
            [
                base / "engine",
                base / "models",
                words,
                "--local-whisper",
                "--local-ollama",
                *flags,
            ],
            input=data,
            timeout=20,
            env=env,
        )
        return [json.loads(row) for row in output.splitlines()]

    clip = bytes(4 * 16000 * 4)
    result = run(clip)
    assert result[-1]["final"] == "Local speech!" and result[-1]["model"] == "demo-asr"
    assert [r[0] for r in requests] == [
        "/v1/audio/transcriptions",
        "/api/show",
        "/api/chat",
    ]
    form = requests[0][1]
    assert b"RIFF" in form and b"WAVEfmt " in form and b"demo-asr" in form
    assert b'name="language"' not in form
    assert json.loads(requests[1][1])["model"] == "demo-text"
    for model in ["alias", "large:CLOUD", "demo-cloud"]:
        env["TINYWHIS_OLLAMA_MODEL"] = model
        assert run(clip)[-1]["final"] == "Local speech"
        assert all(
            path != "/api/chat" and b"Local speech" not in body
            for path, body in requests
        )
    env["TINYWHIS_OLLAMA_MODEL"] = "demo-text"
    run(clip, "--language", "en", "--terminal")
    assert len(requests) == 1 and b'name="language"' in requests[0][1]
    transcript = "ساعت 8 می خوابم. تلفن ۰۹۱۲۱۲۳۴۵۶۷"
    fa = run(clip, "--language", "fa")[-1]
    assert fa["raw"] == transcript
    assert fa["final"] == "ساعت ۸ می‌خوابم. تلفن 09121234567"
    for flag in ["--terminal", "--verbatim"]:
        assert run(clip, "--language", "fa", flag)[-1]["final"] == transcript
    assert run(clip, "--language", "en")[-1]["final"] == transcript
    transcript = "Local speech"
    # Undetected speech at startup must not discard the first thirty seconds.
    result = run(bytes(31 * 16000 * 4) + clip)
    assert result[-1]["seconds"] > 34
    assert len(requests[0][1]) > 34 * 16000 * 2
    env["TINYWHIS_OLLAMA_PORT"] = "0"
    result = run(clip)
    assert result[-1]["final"] == "Local speech" and any(
        "warning" in item for item in result
    )
    server.shutdown()
    print(
        "Local model IDs, ports, WAV, auto language, retained audio, terminal and fallback passed"
    )

# A managed decoder must never turn digital silence into an invented word.
with tempfile.TemporaryDirectory() as tmp:
    words = Path(tmp) / "dictionary.txt"
    words.touch()
    output = subprocess.check_output(
        [base / "engine", base / "models", words, "--local-whisper"],
        input=bytes(3 * 16000 * 4),
        timeout=10,
        env=dict(os.environ, TINYWHIS_WHISPER_FILE=str(Path(tmp) / "unused.bin")),
    )
    assert json.loads(output.splitlines()[-1])["final"] == ""
    print("Managed Whisper ignores digital silence")
