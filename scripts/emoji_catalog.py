"""Generate src/emoji.tsv from the unpacked emojibase-data@18.0.0 npm package."""

import json
import re
import sys
import unicodedata
from pathlib import Path

root = Path(sys.argv[1]) / "en"
entries = json.loads((root / "data.json").read_text())
codes = json.loads((root / "shortcodes/emojibase.json").read_text())
names = {}


def add(name, icon):
    name = (
        name.lower().replace("&", " and ").replace("#", " hash ").replace("*", " star ")
    )
    name = name.replace("’", "").replace("'", "").replace("æ", "ae").replace("ø", "o")
    name = unicodedata.normalize("NFKD", name).encode("ascii", "ignore").decode()
    key = re.sub("[^a-z0-9]+", " ", name).strip()
    if key:
        names.setdefault(key, icon)


icons = set()
for item in entries:
    if item.get("group") in (None, 2):
        continue
    for variant in [item, *item.get("skins", [])]:
        label, icon = variant["label"], variant["emoji"]
        icons.add(icon)
        add(label, icon)
        if label.startswith("flag: "):
            country = label[6:]
            for alias in [country + " flag", "flag of " + country, country]:
                add(alias, icon)
        if label.startswith("keycap: ") and label[8:].isdigit():
            add(
                "keycap "
                + [
                    "zero",
                    "one",
                    "two",
                    "three",
                    "four",
                    "five",
                    "six",
                    "seven",
                    "eight",
                    "nine",
                    "ten",
                ][int(label[8:])],
                icon,
            )

for item in entries:
    if item["emoji"] not in icons:
        continue
    aliases = codes.get(item["hexcode"], [])
    for alias in [aliases] if isinstance(aliases, str) else aliases:
        if len(alias) > 2 and not alias.startswith(("+", "-")):
            add(alias, item["emoji"])

# The pre-existing "sunglasses" shortcut means the face wearing them.
add("dark sunglasses", "🕶️")
for line in Path("scripts/emoji_aliases.tsv").read_text().splitlines():
    name, icon = line.split(chr(9))
    assert icon in icons
    names[name] = icon
assert icons == set(names.values())
print(len(icons), len(names), "missing", icons - set(names.values()))
Path("src/emoji.tsv").write_text(
    "".join(f"{name}\t{names[name]}\n" for name in sorted(names))
)
