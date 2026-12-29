#!/usr/bin/env bash
# O mesmo teste do motor, mas com o compilador e a biblioteca C++ do Android (NDK em ANDROID_HOME).
# A conta pode sair diferente da do g++: foi assim que o Dolby passou nos testes e ficou mudo no celular (0.22.0).
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export tmp cxx
cxx=$(find "$ANDROID_HOME/ndk" -name x86_64-linux-android26-clang++ | sort | tail -1)
ls test/PullTest.cpp engine/*.cpp dsp/*.cpp decoders/*.cpp decoders/opus/*.cpp |
  xargs -P "$(nproc)" -I{} sh -c '"$cxx" -std=c++17 -O2 -w -c "$1" -o "$tmp/$(echo "$1" | tr / _).o"' _ {}
"$cxx" -static "$tmp"/*.o -o "$tmp/pull"
# O Android não tem /tmp: sem isto o teste não acha onde criar arquivo.
TMPDIR="$tmp" "$tmp/pull"
