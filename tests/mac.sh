#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/native-tests
cp tests/native.swift build/native-tests/main.swift
sources=()
for f in macos/*.swift; do
  if [[ "$f" != macos/main.swift ]]; then sources+=("$f"); fi
done
export TINYWHIS_TEST_RESOURCES="$PWD/build/TinyWhis.app/Contents/Resources"
swiftc -D NATIVE_TESTS "${sources[@]}" build/native-tests/main.swift -o build/native-tests/checks
build/native-tests/checks
cat tests/live-draft.swift macos/InsertionContext.swift macos/LiveDraft.swift >build/draft-test.swift
swift build/draft-test.swift
