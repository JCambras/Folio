#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/FolioCreation.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
export FOLIO_TEST_ROOT="$scratch/projects" FOLIO_READING_MODE=1
mkdir -p "$FOLIO_TEST_ROOT"
touch "$FOLIO_TEST_ROOT/.isolated"
ln -s "$PWD/Assets/ffmpeg" "$scratch/ffmpeg"
"$scratch/ffmpeg" -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=260:sample_rate=22050:duration=338" -b:a 32k "$FOLIO_TEST_ROOT/long.mp3"
"$scratch/ffmpeg" -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=180:sample_rate=22050:duration=300" "$FOLIO_TEST_ROOT/exact.wav"
for seconds in 1011 2 8; do
    "$scratch/ffmpeg" -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=260:sample_rate=22050:duration=$seconds" "$FOLIO_TEST_ROOT/$seconds.wav"
done
bash Tools/compile.sh -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 -j 4 \
    -module-cache-path "${FOLIO_CACHE:-$scratch/modules}" \
    Sources/{Fold,Palette,Models,AudioEngine,Eleven,Direction,Pace,Production,Writer,ReaderIndex}.swift Tests/CreationChecks.swift -o "$scratch/FolioCreationChecks"
"$scratch/FolioCreationChecks"
bash Tools/compile.sh -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 -j 4 \
    -module-cache-path "${FOLIO_CACHE:-$scratch/modules}" \
    Sources/{Models,Bookshelf}.swift Tests/BookshelfChecks.swift -o "$scratch/ShelfChecks"
"$scratch/ShelfChecks"
