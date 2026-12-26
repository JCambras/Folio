#!/bin/bash
# Build from a clean staging directory, even when the sources live on iCloud Drive.
set -euo pipefail
cd "$(dirname "$0")"
if [[ ! -x Assets/ffmpeg ]]; then
  echo 'First run bash Tools/setup-ffmpeg.sh from the project root.' >&2
  exit 1
fi
WORK="${FOLIO_BUILD:-$PWD/build}"
mkdir -p "$WORK"
CACHE="${FOLIO_CACHE:-$WORK/modules}"
mkdir -p "$CACHE"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/FolioStage.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
OUT="$STAGE/Folio.app"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
bash Tools/compile.sh -O -swift-version 5 -parse-as-library -target arm64-apple-macos26.0 -module-cache-path "$CACHE" -j 4 -module-name Folio Sources/*.swift -o "$OUT/Contents/MacOS/Folio"
cp -X Info.plist "$OUT/Contents/"
cp -X Assets/ffmpeg "$OUT/Contents/MacOS/ffmpeg"
chmod 755 "$OUT/Contents/MacOS/"*
cp -X Assets/*.icns Assets/*.ttf Assets/*.txt Assets/*.mp3 "$OUT/Contents/Resources/"
plutil -lint "$OUT/Contents/Info.plist"
codesign --force --timestamp=none --sign - "$OUT/Contents/MacOS/ffmpeg"
codesign --force --timestamp=none --sign - "$OUT"
codesign --verify --deep --strict --verbose=2 "$OUT"
"$OUT/Contents/MacOS/Folio" --verify
if [[ -e "$WORK/Folio.app" ]]; then
    test -f "$WORK/Folio.app/Contents/Info.plist"
    test "$(plutil -extract CFBundleIdentifier raw -o - "$WORK/Folio.app/Contents/Info.plist")" = "com.cambras.folio.studio"
    mv "$WORK/Folio.app" "$STAGE/Last.app"
fi
if ! ditto --norsrc --noextattr "$OUT" "$WORK/Folio.app"; then
    if [[ -d "$STAGE/Last.app" ]]; then mv "$STAGE/Last.app" "$WORK/Folio-backup-$$.app"; fi
    exit 1
fi
codesign --verify --deep "$WORK/Folio.app"
echo "Built $WORK/Folio.app"
