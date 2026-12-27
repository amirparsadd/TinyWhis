"""Generate offline calling-code rules from phonenumberslite==9.0.46 (Apache 2.0)."""

import json
from pathlib import Path

import phonenumbers as p

rules = {}
for code, regions in p.COUNTRY_CODE_TO_REGION_CODE.items():
    region = regions[0]
    meta = (
        p.PhoneMetadata.metadata_for_nongeo_region(code)
        if region == "001"
        else p.PhoneMetadata.metadata_for_region(region)
    )
    rules[code] = [
        [(f.leading_digits_pattern or [""])[-1], f.pattern]
        for f in meta.intl_number_format or meta.number_format
    ]
Path("src/phones.json").write_text(json.dumps(rules, separators=(",", ":")) + "\n")
