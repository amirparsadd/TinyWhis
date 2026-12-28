"""Model setup integration. Tiny local fixtures, no real model downloads."""

import hashlib
import http.server
import pathlib
import subprocess
import tempfile
import threading

root = pathlib.Path("macos")
fixture = b"whisper model fixture"


class Handler(http.server.BaseHTTPRequestHandler):
    installed = False

    def do_GET(self):
        if self.path == "/api/tags":
            body = (
                b'{"models":[{"name":"qwen3:0.6b"},{"name":"excluded","remote_host":"remote"}]}'
                if Handler.installed
                else b'{"models":[]}'
            )
        else:
            body = fixture
        self.send_response(200)
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        assert self.path == "/api/pull" and not Handler.installed
        assert b"qwen3:0.6b" in self.rfile.read(int(self.headers["content-length"]))
        Handler.installed = True
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'{"total":10,"completed":5}\n{"status":"success"}\n')


with (
    http.server.HTTPServer(("127.0.0.1", 0), Handler) as server,
    tempfile.TemporaryDirectory() as tmp,
):
    threading.Thread(target=server.serve_forever, daemon=True).start()
    d = pathlib.Path(tmp)
    (d / "main.swift").write_text(
        """import SwiftUI
import AppKit
let dictionary = URL(fileURLWithPath:FileManager.default.currentDirectoryPath + "/dictionary.txt")
MainActor.assumeIsolated {
let defs = UserDefaults(suiteName: UUID().uuidString)!
let catalog = [WhisperWeights(name:"base",size:"fixture",sha:"FIXTURE_SHA"), WhisperWeights.catalog[1]]
let speech = ModelSetup(true,defaults:defs,modelBase:"http://127.0.0.1:PORT/",catalog:catalog)
let text = ModelSetup(false,defaults:defs,port:PORT)
@MainActor func settle(_ setup:ModelSetup) {
  let end = Date().addingTimeInterval(10)
  while setup.working && Date() < end { RunLoop.main.run(until:Date().addingTimeInterval(0.02)) }
  precondition(!setup.working)
}
defs.set("base",forKey:"whisperChoice")
defs.set(true,forKey:"whisperEnabled")
speech.choice = "base"
speech.restore()
settle(speech)
assert(!ModelSettings(defs).whisper && speech.failedChoice == "base")
assert(speech.choice.isEmpty && defs.string(forKey:"whisperChoice") == nil)
speech.select("base")
assert(!ModelSettings(defs).whisper)
settle(speech)
assert(ModelSettings(defs).whisper && ModelSettings(defs).environment["TINYWHIS_WHISPER_FILE"]!.hasSuffix("ggml-base.bin"))
speech.restore()
settle(speech)
assert(ModelSettings(defs).whisper)
speech.select("tiny")
settle(speech)
assert(ModelSettings(defs).whisper && !FileManager.default.fileExists(atPath:WhisperWeights.catalog[1].file.path))
speech.select("base")
speech.select("")
settle(speech)
assert(!ModelSettings(defs).whisper)
text.choice = "qwen3:0.6b"
text.restore()
settle(text)
assert(!ModelSettings(defs).ollama && text.failedChoice == "qwen3:0.6b")
text.select("qwen3:0.6b")
settle(text)
assert(ModelSettings(defs).ollama && text.installed == ["qwen3:0.6b"])
text.restore()
settle(text)
assert(ModelSettings(defs).ollama)
text.select("")
assert(!ModelSettings(defs).ollama)
print("Download, hash mismatch, cache, cancellation, Ollama pull and reuse passed")
}
""".replace("PORT", str(server.server_port)).replace(
            "FIXTURE_SHA", hashlib.sha256(fixture).hexdigest()
        )
    )
    subprocess.run(
        [
            "swiftc",
            "-target",
            subprocess.check_output(["uname", "-m"], text=True).strip()
            + "-apple-macosx14.0",
            root / "Providers.swift",
            root / "Style.swift",
            root / "Preferences.swift",
            root / "ModelSetup.swift",
            d / "main.swift",
            "-o",
            d / "check",
        ],
        check=True,
    )
    subprocess.run([d / "check"], cwd=d, check=True)
    assert Handler.installed
    server.shutdown()
