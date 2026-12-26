#!/bin/bash
# Offline CLI checks. No signing identities or Apple account required.
set -euo pipefail
cd "$(dirname "$0")/.."
unset FOLIO_TEAM_ID FOLIO_NOTARY_PROFILE
reject() {
    local expected="$1" output
    shift
    if output="$(bash Tools/distribution.sh "$@" 2>&1)"; then
        echo "Unexpected success, expected $expected" >&2
        exit 1
    fi
    [[ "$output" == *"$expected"* && "$output" != *PRIVATE_FIXTURE* ]] || {
        echo "Expected safe diagnostic containing $expected" >&2
        exit 1
    }
}

reject FOLIO_TEAM_ID --submit
export FOLIO_TEAM_ID=ABCDE12345
reject FOLIO_NOTARY_PROFILE --submit
tmp="$(mktemp -d "${TMPDIR:-/tmp}/FolioTest.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
if ! command -v codesign >/dev/null; then
    # Simulate a signature failure on non-Mac test hosts only.
    [[ "$(uname)" != Darwin && $# == 0 ]] || exit 1
    printf '#!/bin/bash\nexit 1\n' > "$tmp/codesign"
    chmod +x "$tmp/codesign"
    export PATH="$tmp:$PATH"
fi
touch "$tmp/invalid.dmg"
reject 'Developer ID signature' --verify "$tmp/invalid.dmg"
# On Mac CI, also reject the actual ad hoc image.
if [[ $# == 1 ]]; then
    test -s "$1"
    reject 'Developer ID signature' --verify "$1"
fi

export PATH="$tmp:$PATH"
export FOLIO_NOTARY_PROFILE=PRIVATE_FIXTURE
cat > "$tmp/security" <<'STUB'
#!/bin/bash
echo '0 valid identities found'
STUB
chmod +x "$tmp/security"
reject 'Developer ID Application' --submit
cat > "$tmp/security" <<'STUB'
#!/bin/bash
echo '  1) 1234567890123456789012345678901234567890 "Developer ID Application: Test (ABCDE12345)"'
STUB
cat > "$tmp/xcrun" <<'STUB'
#!/bin/bash
echo "Error for $*" >&2
exit 1
STUB
chmod +x "$tmp/xcrun"
reject 'Keychain profile' --submit

# Exercise submission only in a disposable checkout with simulated Apple tools.
mkdir "$tmp/Tools"
cp Tools/distribution.sh "$tmp/Tools/"
cd "$tmp"
cat > build.sh <<'STUB'
mkdir -p "$FOLIO_BUILD/Folio.app/Contents/MacOS"
touch "$FOLIO_BUILD/Folio.app/Contents/MacOS/ffmpeg"
printf "#!/bin/bash\nexit 0\n" > "$FOLIO_BUILD/Folio.app/Contents/MacOS/Folio"
chmod +x "$FOLIO_BUILD/Folio.app/Contents/MacOS/Folio"
STUB
echo 'touch "$FOLIO_BUILD/Folio.dmg"' > package.sh
cat > xcrun <<'STUB'
#!/bin/bash
case "$1 $2" in
    'notarytool history') exit 0 ;;
    'notarytool submit') echo '{"status":"Invalid","id":"test-id"}' ;;
    *) exit 1 ;;
esac
STUB
printf '#!/bin/bash\nexit 0\n' > codesign
chmod +x codesign
printf '#!/bin/bash\necho Invalid\n' > plutil
chmod +x plutil
reject 'not accepted' --submit
test ! -e build/distribution/Folio.dmg
printf '#!/bin/bash\necho Accepted\n' > plutil
reject 'Stapling failed' --submit

printf '#!/bin/bash\nexit 0\n' > xcrun
cp codesign hdiutil
printf '#!/bin/bash\nexit 1\n' > spctl
chmod +x spctl
reject 'Gatekeeper' --verify "$tmp/invalid.dmg"
cat > xcrun <<'STUB'
#!/bin/bash
case "$1 $2" in
    'notarytool submit') echo '{"status":"Accepted","id":"test-id"}' ;;
    *) exit 0 ;;
esac
STUB
printf '#!/bin/bash\n[[ "$*" == *"type open"* ]]\n' > spctl
reject 'Gatekeeper rejected Folio.app' --submit
test ! -e build/distribution/Folio.dmg
cp codesign spctl
bash Tools/distribution.sh --submit >/dev/null
test -f build/distribution/Folio.dmg
echo 'Distribution checks passed.'
