#!/bin/bash
# Run on an Apple silicon Mac with Swift and the macOS 26 SDK or later.
# Uses the source package's local ffmpeg, no API key, no internet or user projects.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 Tests/Listening/check.py
scratch="$(mktemp -d "${TMPDIR:-/tmp}/folio-check.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
export FOLIO_TEST_ROOT="$scratch/fixtures"
export FOLIO_READING_MODE=1
mkdir -p "$FOLIO_TEST_ROOT"
touch "$FOLIO_TEST_ROOT/.isolated"
cache="${FOLIO_CACHE:-$scratch/modules}"
mkdir -p "$cache"
test -f Assets/ffmpeg || { echo 'Run bash Tools/setup-ffmpeg.sh before testing.' >&2; exit 1; }
cp -X Assets/ffmpeg "$scratch/ffmpeg"
chmod +x "$scratch/ffmpeg"

# Compile the real API code in an isolated fixture with credentials stubbed and
# every HTTP exchange handled in memory by the URL protocol test double.
# A fixture can stop the current task just after the provider writes its reply.
# Refuse to continue if an injection no longer matches the app sources.
sed -e 's/let config = URLSessionConfiguration.ephemeral/let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [VoiceFixtureURLProtocol.self]/' \
    -e 's/try data.write(to:url, options:.atomic)/&; VoiceFixtureURLProtocol.afterWrite()/' \
    -e 's/ElevenKeychain.read()/"dummy-test"/g' \
    -e 's/try replacement.isEmpty ? "dummy-test"/replacement.isEmpty ? "dummy-test"/' \
    Sources/Eleven.swift > "$scratch/Eleven.swift"
grep -Fq 'config.protocolClasses = [VoiceFixtureURLProtocol.self]' "$scratch/Eleven.swift"
grep -Fq 'VoiceFixtureURLProtocol.afterWrite()' "$scratch/Eleven.swift"
grep -Fq 'key:"dummy-test")' "$scratch/Eleven.swift"
if grep -Fq 'ElevenKeychain.read()' "$scratch/Eleven.swift"; then exit 1; fi
cat Tests/ElevenChecks.swift >> "$scratch/Eleven.swift"
cat Sources/Personas.swift Tests/PersonaChecks.swift > "$scratch/Personas.swift"

echo 'Compiling isolated Folio checks…'
bash Tools/compile.sh -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 \
    -module-cache-path "$cache" -module-name FolioOffline -j 4 \
    Sources/{Fold,Palette,Models,AudioEngine,Importer,Writer,Direction,Pace,Production}.swift \
    "$scratch/Eleven.swift" "$scratch/Personas.swift" \
    Tests/{DirectionChecks,PaceChecks,DeeperChecks,WriterChecks,AudioChecks,Offline}.swift -o "$scratch/folio-check"
repo="$PWD"
cd "$scratch"
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=190:sample_rate=22050:duration=17" -ac 1 fixtures/voice-1.aiff
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=309:sample_rate=44100:duration=13" -ac 1 -c:a libmp3lame -b:a 128k fixtures/voice-2.mp3
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "anullsrc=r=44100:cl=mono" -t 1 fixtures/silent.wav
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "anullsrc=r=44100:cl=mono" -t 1 fixtures/silent.mp3
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=300:duration=1" -af volume=20 fixtures/clipped.wav
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=300:duration=2" -af "apad=pad_dur=2" fixtures/tail.wav
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=300:duration=2" -af "adelay=2000" fixtures/head.wav
./ffmpeg -nostdin -hide_banner -loglevel error -f lavfi -i "sine=f=300:duration=2" -af "volume=0.008" fixtures/quiet.wav
./folio-check

bash "$repo/Tools/compile.sh" -swift-version 5 -target arm64-apple-macos26.0 -module-cache-path "$cache" \
    "$repo"/Sources/{Models,ReaderIndex}.swift "$repo"/Tests/ReaderChecks.swift -o "$scratch/reader-check"
./reader-check

bash "$repo/Tools/compile.sh" -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 -module-cache-path "$cache" \
    "$repo"/Sources/Fold.swift "$repo"/Tests/FoldChecks.swift -o "$scratch/fold-check"
./fold-check
