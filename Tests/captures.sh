#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/FolioCapture.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
ln -s "$PWD/Assets/ffmpeg" "$scratch/ffmpeg"
export FOLIO_READING_MODE=1
bash Tools/compile.sh -parse-as-library -swift-version 5 -target arm64-apple-macos26.0 \
    -module-cache-path "${FOLIO_CACHE:-$scratch/modules}" -j 4 \
    Sources/{Models,Importer,Bookshelf}.swift Tests/CaptureChecks.swift -o "$scratch/FolioCaptures"
"$scratch/FolioCaptures"
