#!/bin/bash
set -euo pipefail
version=1.9.6
src=build/whisper.cpp-$version
archive=build/whisper.tgz
if [[ ! -f "$archive" ]]; then
  curl -fsSL --retry 3 "https://codeload.github.com/ggml-org/whisper.cpp/tar.gz/refs/tags/v$version" -o "$archive.part"
  mv "$archive.part" "$archive"
fi
echo "7ab15dc88022d2425ad94dcffd8abbf1b6d7018089b4e48d6b40780738e0b445  $archive" | shasum -a 256 -c -
[[ -d "$src" ]] || tar xzf "$archive" -C build
cmake -S "$src" -B build/whisper-cmake -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=OFF -DWHISPER_BUILD_TESTS=OFF -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON -DCMAKE_EXE_LINKER_FLAGS=-Wl,-dead_strip -DCMAKE_BUILD_TYPE=MinSizeRel -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0
cmake --build build/whisper-cmake --target whisper-cli -j 4
cp build/whisper-cmake/bin/whisper-cli "$1/whisper-cli"
cp "$src/LICENSE" "$1/whisper-LICENSE"
strip -x "$1/whisper-cli"
codesign --force --sign - "$1/whisper-cli"
