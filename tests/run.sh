#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tests/localization.py
cargo fmt --check
cargo clippy --locked --all-targets --all-features --no-deps -- -D warnings
cargo test --locked --all-features
python3 -m compileall -q desktop tests scripts vendor/fetch.py prepare.py
if [[ "$(uname)" == Darwin ]]; then
  bash macos/build.sh
  bash tests/mac.sh
  python3 tests/fixtures.py
  for suite in setup provider engine nonspeech; do python3 "tests/$suite.py"; done
fi
