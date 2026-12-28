"""Integration with the packaged engine and generated fixtures on macOS."""

import json
import re
import subprocess
import tempfile
import time
from pathlib import Path

base = Path("build/TinyWhis.app/Contents/Resources")
with tempfile.TemporaryDirectory() as tmp:
    words = Path(tmp) / "words.txt"
    words.write_text("")

    def test(name, lang=None, *flags):
        data = Path(f"build/fixtures/{name}.raw").read_bytes()
        start = time.perf_counter()
        output = subprocess.check_output(
            [base / "engine", base / "models", words, *flags], input=data, timeout=210
        )
        rows = [json.loads(line) for line in output.splitlines()]
        last = rows[-1]
        print(
            name,
            round(time.perf_counter() - start, 2),
            last.get("language"),
            last["final"][-95:],
            flush=True,
        )
        assert sum("final" in r for r in rows) == 1
        if lang:
            assert last["language"] == lang
        return last["final"]

    assert not test("silence")
    first = test("question", "en")
    (Path(tmp) / "snippets.json").write_text(
        json.dumps({first.rstrip("?"): "Line one\n\nLine two"})
    )
    assert test("question", "en") == "Line one\n\nLine two"
    if first.endswith("?"):
        (Path(tmp) / "snippets.json").write_text(
            json.dumps({first[:-1]: "Statement", first: "Question"})
        )
        assert test("question", "en") == "Question"
    # Missing packs never start a download, even for an explicit language.
    unavailable = subprocess.run(
        [base / "engine", base / "models", words, "--language", "es"],
        input=b"",
        capture_output=True,
        timeout=10,
    )
    assert unavailable.returncode and b"not installed" in unavailable.stdout
    assert not (Path(tmp) / "models").exists()

    def spoken(value):
        return re.sub(r"[^a-z ]", "", value.lower())

    assert "draft" in first.lower()
    assert "the package" in spoken(test("pause", "en"))
    if Path("build/fixtures/immediate.raw").exists():
        assert "the package tomorrow morning" in spoken(test("immediate", "en"))
        fixed = test("immediate", "en", "--language", "en")
        assert "the package tomorrow morning" in spoken(fixed)

    # eSpeak NG generated both fixtures. Check clauses independently of punctuation.
    import random
    from array import array

    def clip(lang):
        return subprocess.check_output(
            [
                "ffmpeg",
                "-loglevel",
                "error",
                "-i",
                f"tests/audio/{lang}.wav",
                "-ar",
                "16000",
                "-f",
                "f32le",
                "-",
            ]
        )

    en, fa = clip("en"), clip("fa")
    rng = random.Random(23)
    for title, raw, clauses in [
        ("persian", fa, ["سلام", "امروز"]),
        ("bilingual", fa + bytes(32000) + en, ["سلام", "package", "tomorrow"]),
        (
            "quiet",
            array("f", (x * 0.015 for x in array("f", en))).tobytes()
            + bytes(64000)
            + en,
            ["package", "tomorrow"],
        ),
        (
            "noise",
            array(
                "f", (x + rng.uniform(-0.002, 0.002) for x in array("f", en))
            ).tobytes(),
            ["package", "tomorrow"],
        ),
    ]:
        output = subprocess.check_output(
            [base / "engine", base / "models", words], input=raw, timeout=30
        )
        row = json.loads(output.splitlines()[-1])
        dropped = [part for part in clauses if part not in row["final"].lower()]
        print(title, "missing clauses", dropped, flush=True)
        assert not dropped
        assert row["review"] is False

    # An unverifiable cache entry must not interrupt automatic dictation.
    if Path("build/fixtures/dutch.raw").exists():
        cache = Path(tmp) / "models"
        cache.mkdir()
        pack = cache / "nl-sv-no-da-is-af.tzf"
        pack.write_bytes(b"unverified")
        test("dutch")
        pack.with_suffix(".digest").write_text("0" * 40)
        test("dutch")
        explicit = subprocess.run(
            [base / "engine", base / "models", words, "--language", "nl"],
            input=b"",
            capture_output=True,
            timeout=10,
        )
        assert explicit.returncode and b"needs repair" in explicit.stdout
