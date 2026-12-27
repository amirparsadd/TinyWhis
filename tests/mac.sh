#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/native-tests
cp macos/*.swift build/native-tests/
cd build/native-tests
python3 - <<'PY'
p='Audio.swift'
s=open(p).read()
s=s[:s.index('let resources')]+'''let resources=URL(fileURLWithPath:FileManager.default.currentDirectoryPath+"/../TinyWhis.app/Contents/Resources")
let worker=resources.appendingPathComponent("engine")
let sandbox=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let dictionary=sandbox.appendingPathComponent("dictionary.txt")
'''+s[s.index('func saveWords'):]
open(p,'w').write(s)
p='main.swift'
s=open(p).read().split('let app = NSApplication.shared')[0]
open(p,'w').write(s+open('../../tests/native.swift').read())
PY
swiftc *.swift -o checks
./checks
cat ../../tests/live-draft.swift InsertionContext.swift LiveDraft.swift >../draft-test.swift
swift ../draft-test.swift
