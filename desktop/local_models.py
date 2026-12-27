"""Loopback-only Ollama management. Never follow redirects or use proxies."""

import json
import os
from http.client import HTTPConnection

preferred = os.getenv("TINYWHIS_OLLAMA_MODEL", "qwen3:0.6b").strip()


def is_local(name):
    return bool(name) and not name.lower().endswith(("-cloud", ":cloud"))


def request(model=None, progress=None, cancel=None):
    port = int(os.getenv("TINYWHIS_OLLAMA_PORT", "11434"))
    if not 0 < port <= 65535:
        raise ValueError("Invalid Ollama port")
    client = HTTPConnection("127.0.0.1", port, timeout=30 if model else 3)
    try:
        if model:
            client.request(
                "POST",
                "/api/pull",
                json.dumps({"model": model, "stream": True}),
                {"Content-Type": "application/json"},
            )
        else:
            client.request("GET", "/api/tags")
        response = client.getresponse()
        if response.status != 200:
            raise OSError("Ollama request failed")
        if model:
            for line in response:
                if cancel and cancel.is_set():
                    return
                result = json.loads(line)
                if result.get("status") == "success":
                    return
                if progress and result.get("total"):
                    progress(int(result.get("completed", 0) * 100 / result["total"]))
            raise OSError("Download stopped")
        result = json.load(response)
        return sorted(
            {
                item["name"]
                for item in result["models"]
                if isinstance(item.get("name"), str)
                and not item.get("remote_host")
                and not item.get("remote_model")
                and is_local(item["name"])
            }
        )
    finally:
        client.close()
