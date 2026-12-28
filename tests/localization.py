"""Require Persian translations for static controls and notices."""

import re
from pathlib import Path

root = Path("macos")
keys = set()
for file in root.glob("*.swift"):
    keys.update(
        re.findall(
            r'(?:Text|TextField|Label|Toggle|Picker|Button|L|notice|fail|alert|accessibilityLabel)\("([^"\\]+)"(?=[,)])',
            file.read_text(encoding="utf-8"),
        )
    )
fa = set(
    re.findall(
        r'^"(.+?)"\s*=',
        (root / "fa.lproj/Localizable.strings").read_text(encoding="utf-8"),
        re.M,
    )
)
# Cover generated status messages, fallback errors and both server discovery paths.
for file in root.glob("*.swift"):
    source = file.read_text(encoding="utf-8")
    keys.update(
        re.findall(
            r'(?:fallback:\s*|problem\(|(?:warning|result|message)\s*=\s*|\["error":\s*)"([^"\\]+)"(?!\s*\+)',
            source,
        )
    )
missing = keys - fa - {"English", "فارسی", "TinyWhis", "TinyASR", "Whisper", "Ollama"}
assert not missing, sorted(missing)
