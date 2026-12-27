"""Compile CLDR 49.1.0 annotations and annotationsDerived for supported speech locales."""

import json
import sys
import zlib
from pathlib import Path

base, derived = map(Path, sys.argv[1:])
icons = {
    v.replace("\ufe0f", ""): v
    for line in Path("src/emoji.tsv").read_text().splitlines()
    for v in [line.split("\t")[1]]
}
codes = json.loads(Path("src/packs.json").read_text())
mapping = {
    "zh-Hant": "zh-Hant",
    "ku-Sorani": "ckb",
    "sr_latn": "sr-Latn",
}
index = {}
output = bytearray()
for code in sorted({mapping.get(c, c.split("-")[0]) for c in codes} - {"en"}):
    names = {}
    for root, section in [(base, "annotations"), (derived, "annotationsDerived")]:
        file = root / section / code / "annotations.json"
        if not file.exists():
            continue
        for symbol, row in (
            json.loads(file.read_text())[section].get("annotations", {}).items()
        ):
            icon = icons.get(symbol.replace("\ufe0f", ""))
            if not icon:
                continue
            for name in row.get("tts", []):
                key = " ".join(
                    name.lower()
                    .replace("،", " ")
                    .replace(",", " ")
                    .replace(":", " ")
                    .replace("：", " ")
                    .replace("\u200c", " ")
                    .split()
                )
                if key:
                    names.setdefault(key, icon)
    for alias in Path("scripts/emoji_local_aliases.tsv").read_text().splitlines():
        lang, label, icon = alias.split("\t")
        if lang == code:
            names[label] = icon
    if not names:
        raise ValueError(f"No labels for {code}")
    block = zlib.compress(
        "".join(f"{key}\t{icon}\n" for key, icon in sorted(names.items())).encode(), 9
    )
    index[code] = [len(output), len(block)]
    output.extend(block)
print(len(index), len(output))
Path("src/emoji-locales.bin").write_bytes(output)
Path("src/emoji-locales.json").write_text(json.dumps(index, sort_keys=True) + "\n")
