#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
WORK="${FOLIO_BUILD:-$PWD/build}"
DEST="${1:-$WORK}"
mkdir -p "$DEST"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/FolioDisk.XXXXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/install"
codesign --verify --deep "$WORK/Folio.app"
ditto --norsrc --noextattr "$WORK/Folio.app" "$STAGE/install/Folio.app"
codesign --verify --deep --strict "$STAGE/install/Folio.app"
cp -X Folio-Quick-Start.html "$STAGE/install/"
ln -s /Applications "$STAGE/install/Applications"
hdiutil makehybrid -hfs -hfs-volume-name Folio -o "$STAGE/disk.dmg" "$STAGE/install"
hdiutil convert -format UDZO -o "$STAGE/Folio.dmg" "$STAGE/disk.dmg"
hdiutil verify "$STAGE/Folio.dmg"
cp -X "$STAGE/Folio.dmg" "$DEST/Folio.dmg"
cp -X Folio-Quick-Start.html "$DEST/Folio-Quick-Start.html"
echo "Created $DEST/Folio.dmg"

