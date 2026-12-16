#!/bin/zsh
set -eu
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$ROOT"
if [[ ! -x Assets/ffmpeg ]]; then
  echo 'First run bash Tools/setup-ffmpeg.sh from the project root.' >&2
  exit 1
fi
D="${1:-$ROOT/build/visual}"
FIX="$ROOT/Tests/Visual"
mkdir -p "$D"
C="$D/FolioVisionCheck.app/Contents"
mkdir -p "$C/MacOS" "$C/Resources"
cat > "$C/Info.plist" <<'XML'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>FolioVisionCheck</string>
<key>CFBundleDisplayName</key><string>Folio Vision Check</string>
<key>CFBundleIdentifier</key><string>local.Folio.CPUVisionAudit</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleExecutable</key><string>FolioVisionCheck</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>LSMinimumSystemVersion</key><string>26.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
XML
cp "$FIX"/{normal.png,rotated.png,slide.mp4} "$C/Resources/"
cp -c Assets/ffmpeg "$C/MacOS/ffmpeg" || cp Assets/ffmpeg "$C/MacOS/ffmpeg"
codesign --force -s - "$C/MacOS/ffmpeg"
bash Tools/compile.sh -swift-version 5 -target arm64-apple-macos26.0 -module-cache-path "${SWIFT_MODULE_CACHE:-$D/cache}" Sources/{Models,Importer}.swift "$FIX/Window.swift" -o "$C/MacOS/FolioVisionCheck"
plutil -lint "$C/Info.plist"
xattr -cr "$D/FolioVisionCheck.app"
codesign --force -s - "$D/FolioVisionCheck.app"
codesign --verify --deep --strict --verbose=2 "$D/FolioVisionCheck.app"
