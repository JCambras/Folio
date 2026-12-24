#!/bin/bash
# From the repo, run bash Tests/Scenes/render.sh [output directory] [scene...].
# Use a logged-in macOS session. The renderer never orders a window on screen.
set -euo pipefail
cd "$(dirname "$0")/../.."
out="${1:-$PWD/build/scenes}"
if (($#)); then shift; fi
mkdir -p "$out"
out="$(cd "$out" && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/FolioScenes.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
export FOLIO_TEST_ROOT="$scratch/fixtures" FOLIO_READING_MODE=1
test -x Assets/ffmpeg || { echo "Run bash Tools/setup-ffmpeg.sh before testing."; exit 1; }
ln -s "$PWD/Assets/ffmpeg" "$scratch/ffmpeg"
mkdir -p "$FOLIO_TEST_ROOT"
touch "$FOLIO_TEST_ROOT/.isolated"
# Three cached chapters of 40 seconds each exceed the 92-second fixture.
"$scratch/ffmpeg" -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=260:sample_rate=22050 -t 40 "$FOLIO_TEST_ROOT/preview.wav"
# Leave room for MP3 priming and padding at normal speed. CreationChecks
# separately verifies that 300 seconds of unencoded audio exceeds the cap.
"$scratch/ffmpeg" -nostdin -hide_banner -loglevel error -f lavfi -i sine=f=260:sample_rate=22050 -t 299.65 "$FOLIO_TEST_ROOT/five-minute.wav"
cache="${FOLIO_CACHE:-$PWD/build/modules}"
mkdir -p "$cache"

# A separate executable keeps the application's preference domain out of reach.
inputs=()
for f in Sources/*.swift; do
    [[ "$f" == Sources/FolioApp.swift ]] || inputs+=("$f")
done
bash Tools/compile.sh -parse-as-library -swift-version 5 -target arm64-apple-macos26.0 \
  -module-cache-path "$cache" -j 4 -module-name FolioScenes \
  "${inputs[@]}" Tests/Scenes/Scenes.swift -o "$scratch/FolioScenes"
"$scratch/FolioScenes" "$out" "$@"
