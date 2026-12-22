#!/usr/bin/env bash
# O APK tem o motor Lume e nenhum outro player?
set -euo pipefail
apk=$1
grep -q 'lib/arm64-v8a/libondalume.so' <(unzip -l "$apk") || { echo "::error::faltou libondalume.so no APK"; exit 1; }
pasta=$(mktemp -d)
trap 'rm -r "$pasta"' EXIT
unzip -q "$apk" 'classes*.dex' -d "$pasta"
for nome in 'androidx/media3' 'com/google/android/exoplayer' 'com/ryanheise' 'Landroid/media/MediaCodec;'; do
  if grep -aq "$nome" "$pasta"/classes*.dex; then echo "::error::$nome apareceu no APK"; exit 1; fi
done
grep -aq 'com/interbus/ondaplayer/engine/LumeNative' "$pasta"/classes*.dex || { echo "::error::a ponte do motor sumiu do APK"; exit 1; }
echo "APK só com o motor Lume."
